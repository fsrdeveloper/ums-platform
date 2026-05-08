package com.ums.user.service;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.ums.user.entity.Role;
import com.ums.user.entity.User;
import com.ums.user.repository.RoleRepository;
import com.ums.user.repository.UserRepository;
import lombok.extern.slf4j.Slf4j;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.context.annotation.Lazy;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import software.amazon.awssdk.services.kinesis.KinesisClient;
import software.amazon.awssdk.services.kinesis.model.DescribeStreamSummaryRequest;
import software.amazon.awssdk.services.kinesis.model.ExpiredIteratorException;
import software.amazon.awssdk.services.kinesis.model.GetRecordsRequest;
import software.amazon.awssdk.services.kinesis.model.GetRecordsResponse;
import software.amazon.awssdk.services.kinesis.model.GetShardIteratorRequest;
import software.amazon.awssdk.services.kinesis.model.GetShardIteratorResponse;
import software.amazon.awssdk.services.kinesis.model.ListShardsRequest;
import software.amazon.awssdk.services.kinesis.model.Record;
import software.amazon.awssdk.services.kinesis.model.ResourceNotFoundException;
import software.amazon.awssdk.services.kinesis.model.ShardIteratorType;

import java.nio.charset.StandardCharsets;
import java.util.List;
import java.util.UUID;

/**
 * Kinesis consumer — polls ums-domain-events every 1 second.
 *
 * Processes:
 *   USER_REGISTERED  → creates user profile row in users schema
 *   USER_SUSPENDED   → marks profile SUSPENDED
 *   USER_DELETED     → soft-deletes profile
 *
 * @Transactional on handleUser* methods must be called via Spring proxy (self-injection)
 * to ensure the transaction is committed. Direct calls from within the same bean
 * would bypass the proxy and silently skip the transaction.
 *
 * Production note: replace with KCL for distributed shard ownership across pods.
 */
@Slf4j
@Service
public class KinesisConsumerService {

    private final KinesisClient   kinesisClient;
    private final UserRepository  userRepository;
    private final RoleRepository  roleRepository;
    private final ObjectMapper    objectMapper;

    @Lazy
    @Autowired
    private KinesisConsumerService self;

    public KinesisConsumerService(KinesisClient kinesisClient,
                                  UserRepository userRepository,
                                  RoleRepository roleRepository,
                                  ObjectMapper objectMapper) {
        this.kinesisClient  = kinesisClient;
        this.userRepository = userRepository;
        this.roleRepository = roleRepository;
        this.objectMapper   = objectMapper;
    }

    @Value("${aws.kinesis.stream-name}")
    private String streamName;

    @Value("${aws.kinesis.consumer.shard-id:shardId-000000000000}")
    private String shardId;

    // Map of shardId → iterator (supports multi-shard streams)
    private final java.util.Map<String, String> shardIterators = new java.util.concurrent.ConcurrentHashMap<>();
    private boolean started    = false;
    private int     pollCount  = 0;
    private int     totalFound = 0;

    @Scheduled(fixedDelay = 1000)
    public void poll() {
        try {
            if (!started) {
                log.info("[Kinesis] Starting consumer — stream={}", streamName);
                // Discover all shards and get TRIM_HORIZON iterator for each
                try {
                    var summary = kinesisClient.describeStreamSummary(
                        DescribeStreamSummaryRequest.builder().streamName(streamName).build());
                    log.info("[Kinesis] Stream status={} openShards={}",
                        summary.streamDescriptionSummary().streamStatusAsString(),
                        summary.streamDescriptionSummary().openShardCount());
                } catch (Exception e) {
                    log.warn("[Kinesis] Could not describe stream: {}", e.getMessage());
                }
                try {
                    var shards = kinesisClient.listShards(
                        ListShardsRequest.builder().streamName(streamName).build()).shards();
                    for (var shard : shards) {
                        String iter = kinesisClient.getShardIterator(
                            GetShardIteratorRequest.builder()
                                .streamName(streamName)
                                .shardId(shard.shardId())
                                .shardIteratorType(ShardIteratorType.TRIM_HORIZON)
                                .build()).shardIterator();
                        shardIterators.put(shard.shardId(), iter);
                        log.info("[Kinesis] Tracking shard={}", shard.shardId());
                    }
                } catch (Exception e) {
                    log.warn("[Kinesis] Could not list shards, falling back to shardId-000000000000: {}", e.getMessage());
                    String iter = kinesisClient.getShardIterator(
                        GetShardIteratorRequest.builder()
                            .streamName(streamName)
                            .shardId(shardId)
                            .shardIteratorType(ShardIteratorType.TRIM_HORIZON)
                            .build()).shardIterator();
                    shardIterators.put(shardId, iter);
                }
                started = true;
            }

            pollCount++;
            java.util.List<String> shardIds = new java.util.ArrayList<>(shardIterators.keySet());
            for (String sid : shardIds) {
                String iterator = shardIterators.get(sid);
                if (iterator == null) continue;
                try {
                    GetRecordsResponse response = kinesisClient.getRecords(
                        GetRecordsRequest.builder()
                            .shardIterator(iterator)
                            .limit(100)
                            .build());

                    java.util.List<Record> records = response.records();
                    totalFound += records.size();

                    if (!records.isEmpty()) {
                        log.info("[Kinesis] shard={} received {} records (total: {})", sid, records.size(), totalFound);
                        records.forEach(this::processRecord);
                    }

                    String next = response.nextShardIterator();
                    if (next != null && !next.isBlank()) {
                        shardIterators.put(sid, next);
                    } else {
                        log.warn("[Kinesis] shard={} null next iterator — resetting", sid);
                        String newIter = kinesisClient.getShardIterator(
                            GetShardIteratorRequest.builder()
                                .streamName(streamName)
                                .shardId(sid)
                                .shardIteratorType(ShardIteratorType.TRIM_HORIZON)
                                .build()).shardIterator();
                        shardIterators.put(sid, newIter);
                    }
                } catch (ExpiredIteratorException e) {
                    log.warn("[Kinesis] shard={} iterator expired — resetting", sid);
                    shardIterators.remove(sid);
                } catch (Exception e) {
                    log.error("[Kinesis] shard={} poll error: {} — {}", sid, e.getClass().getSimpleName(), e.getMessage());
                    shardIterators.remove(sid);
                }
            }

            if (pollCount % 10 == 0) {
                log.info("[Kinesis] Alive — {} polls, {} records processed across {} shards",
                    pollCount, totalFound, shardIterators.size());
            }

        } catch (ResourceNotFoundException e) {
            log.warn("[Kinesis] Stream not found yet — will retry: {}", streamName);
            started = false;
            shardIterators.clear();
        } catch (Exception e) {
            log.error("[Kinesis] Poll error (will retry): {} — {}", e.getClass().getSimpleName(), e.getMessage());
            started = false;
            shardIterators.clear();
        }
    }

        private void processRecord(Record record) {
        try {
            String json = StandardCharsets.UTF_8.decode(record.data().asByteBuffer()).toString();
            log.debug("[Kinesis] Processing record seq={} data={}", record.sequenceNumber(), json);
            JsonNode event     = objectMapper.readTree(json);
            String   eventType = event.path("eventType").asText();
            JsonNode payload   = event.path("payload");

            log.info("[Kinesis] Event type={} seq={}", eventType, record.sequenceNumber());

            switch (eventType) {
                case "USER_REGISTERED" -> self.handleUserRegistered(payload);
                case "USER_SUSPENDED"  -> self.handleUserSuspended(payload);
                case "USER_DELETED"    -> self.handleUserDeleted(payload);
                default -> log.debug("[Kinesis] Skipping unhandled eventType={}", eventType);
            }
        } catch (Exception e) {
            log.error("[Kinesis] Failed to process record seq={}: {}",
                    record.sequenceNumber(), e.getMessage(), e);
        }
    }

    @Transactional
    public void handleUserRegistered(JsonNode payload) {
        String authId = payload.path("userId").asText();
        String email  = payload.path("email").asText();
        log.info("[Kinesis] handleUserRegistered authId={} email={}", authId, email);

        if (userRepository.existsByAuthId(UUID.fromString(authId))) {
            log.info("[Kinesis] Profile already exists for authId={} — skipping", authId);
            return;
        }

        Role memberRole = roleRepository.findByName("MEMBER")
                .orElseThrow(() -> new IllegalStateException(
                        "MEMBER role not found in users schema — check Flyway migration V1"));

        User user = User.builder()
                .authId(UUID.fromString(authId))
                .email(email.toLowerCase())
                .firstName(payload.path("firstName").asText(""))
                .lastName(payload.path("lastName").asText(""))
                .status(User.UserStatus.ACTIVE)
                .build();
        user.getRoles().add(memberRole);

        userRepository.save(user);
        log.info("[Kinesis] User profile CREATED — authId={} email={}", authId, email);
    }

    @Transactional
    public void handleUserSuspended(JsonNode payload) {
        String authId = payload.path("userId").asText();
        userRepository.findByAuthId(UUID.fromString(authId)).ifPresentOrElse(user -> {
            user.setStatus(User.UserStatus.SUSPENDED);
            userRepository.save(user);
            log.info("[Kinesis] User profile SUSPENDED — authId={}", authId);
        }, () -> log.warn("[Kinesis] Suspend: profile not found for authId={}", authId));
    }

    @Transactional
    public void handleUserDeleted(JsonNode payload) {
        String authId = payload.path("userId").asText();
        userRepository.findByAuthId(UUID.fromString(authId)).ifPresentOrElse(user -> {
            user.setStatus(User.UserStatus.DELETED);
            userRepository.save(user);
            log.info("[Kinesis] User profile DELETED — authId={}", authId);
        }, () -> log.warn("[Kinesis] Delete: profile not found for authId={}", authId));
    }


}
