package com.ums.user.service;

import com.fasterxml.jackson.databind.ObjectMapper;
import com.ums.user.entity.User;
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
    public void publishUserCreated(User user, UUID createdBy) {
        publish("USER_CREATED", Map.of(
                "userId",    user.getId().toString(),
                "email",     user.getEmail(),
                "firstName", user.getFirstName(),
                "lastName",  user.getLastName(),
                "createdBy", createdBy != null ? createdBy.toString() : "system",
                "timestamp", Instant.now().toString()
        ), user.getId().toString());
    }

    @Async
    public void publishUserUpdated(User user, UUID updatedBy) {
        publish("USER_UPDATED", Map.of(
                "userId",    user.getId().toString(),
                "updatedBy", updatedBy.toString(),
                "timestamp", Instant.now().toString()
        ), user.getId().toString());
    }

    @Async
    public void publishUserDeleted(UUID userId, UUID deletedBy) {
        publish("USER_DELETED", Map.of(
                "userId",    userId.toString(),
                "deletedBy", deletedBy.toString(),
                "timestamp", Instant.now().toString()
        ), userId.toString());
    }

    @Async
    public void publishUserSuspended(UUID userId, UUID suspendedBy) {
        publish("USER_SUSPENDED", Map.of(
                "userId",      userId.toString(),
                "suspendedBy", suspendedBy.toString(),
                "timestamp",   Instant.now().toString()
        ), userId.toString());
    }

    @Async
    public void publishRoleAssigned(UUID userId, String roleName, UUID assignedBy) {
        publish("ROLE_ASSIGNED", Map.of(
                "userId",     userId.toString(),
                "roleName",   roleName,
                "assignedBy", assignedBy.toString(),
                "timestamp",  Instant.now().toString()
        ), userId.toString());
    }

    private void publish(String eventType, Map<String, Object> payload, String partitionKey) {
        try {
            Map<String, Object> event = Map.of(
                    "eventType", eventType,
                    "source",    "user-service",
                    "timestamp", Instant.now().toString(),
                    "payload",   payload
            );
            byte[] data = objectMapper.writeValueAsBytes(event);
            kinesisClient.putRecord(PutRecordRequest.builder()
                    .streamName(streamName)
                    .partitionKey(partitionKey)
                    .data(SdkBytes.fromByteArray(data))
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
