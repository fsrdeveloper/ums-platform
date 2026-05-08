package com.ums.team.service;

import com.fasterxml.jackson.databind.ObjectMapper;
import com.ums.team.entity.Team;
import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.scheduling.annotation.Async;
import org.springframework.stereotype.Service;
import software.amazon.awssdk.core.SdkBytes;
import software.amazon.awssdk.services.kinesis.KinesisClient;
import software.amazon.awssdk.services.kinesis.model.PutRecordRequest;

import java.time.Instant;
import java.util.Map;
import java.util.UUID;

@Slf4j
@Service
@RequiredArgsConstructor
public class KinesisEventService {

    private final KinesisClient kinesisClient;
    private final ObjectMapper  objectMapper;

    @Value("${aws.kinesis.stream-name}")
    private String streamName;

    @Value("${OPENSEARCH_URL:http://localhost:9200}")
    private String opensearchUrl;

    @Async
    public void publishTeamCreated(Team team, UUID createdBy) {
        publish("TEAM_CREATED", Map.of(
                "teamId",    team.getId().toString(),
                "name",      team.getName(),
                "ownerId",   team.getOwnerId().toString(),
                "createdBy", createdBy.toString(),
                "timestamp", Instant.now().toString()
        ), team.getId().toString());
    }

    @Async
    public void publishMemberAdded(UUID teamId, UUID userId, String role, UUID addedBy) {
        publish("TEAM_MEMBER_ADDED", Map.of(
                "teamId",    teamId.toString(),
                "userId",    userId.toString(),
                "role",      role,
                "addedBy",   addedBy.toString(),
                "timestamp", Instant.now().toString()
        ), teamId.toString());
    }

    @Async
    public void publishMemberRemoved(UUID teamId, UUID userId, UUID removedBy) {
        publish("TEAM_MEMBER_REMOVED", Map.of(
                "teamId",    teamId.toString(),
                "userId",    userId.toString(),
                "removedBy", removedBy.toString(),
                "timestamp", Instant.now().toString()
        ), teamId.toString());
    }

    private void publish(String eventType, Map<String, Object> payload, String partitionKey) {
        try {
            Map<String, Object> event = Map.of(
                    "eventType", eventType,
                    "source",    "team-service",
                    "version",   "1.0",
                    "timestamp", Instant.now().toString(),
                    "payload",   payload);
            kinesisClient.putRecord(PutRecordRequest.builder()
                    .streamName(streamName)
                    .partitionKey(partitionKey)
                    .data(SdkBytes.fromByteArray(objectMapper.writeValueAsBytes(event)))
                    .build());
            log.debug("Published {} to Kinesis", eventType);
        } catch (Exception e) {
            log.error("Failed to publish {} to Kinesis: {}", eventType, e.getMessage(), e);
        }
    }

    private void writeToOpenSearch(String eventType, Map<String, Object> event) {
        try {
            String body = objectMapper.writeValueAsString(event);
            var request = java.net.http.HttpRequest.newBuilder()
                    .uri(java.net.URI.create(opensearchUrl + "/ums-audit/_doc"))
                    .header("Content-Type", "application/json")
                    .POST(java.net.http.HttpRequest.BodyPublishers.ofString(body))
                    .timeout(java.time.Duration.ofSeconds(3))
                    .build();
            var client = java.net.http.HttpClient.newHttpClient();
            var response = client.send(request, java.net.http.HttpResponse.BodyHandlers.ofString());
            if (response.statusCode() < 300) {
                log.debug("Indexed {} to OpenSearch", eventType);
            } else {
                log.warn("OpenSearch indexing failed for {}: HTTP {}", eventType, response.statusCode());
            }
        } catch (Exception e) {
            log.warn("Could not index {} to OpenSearch (non-critical): {}", eventType, e.getMessage());
        }
    }
}
