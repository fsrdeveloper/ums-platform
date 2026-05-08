package com.ums.auth.service;

import com.fasterxml.jackson.databind.ObjectMapper;
import com.ums.auth.entity.User;
import io.github.resilience4j.circuitbreaker.CircuitBreaker;
import io.micrometer.core.instrument.MeterRegistry;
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

@Slf4j
@Service
@RequiredArgsConstructor
public class KinesisEventService {

    private final KinesisClient  kinesisClient;
    private final ObjectMapper   objectMapper;
    private final CircuitBreaker kinesisCircuitBreaker;
    private final MeterRegistry  meterRegistry;

    @Value("${aws.kinesis.stream-name}")
    private String streamName;

    @Value("${OPENSEARCH_URL:http://localhost:9200}")
    private String opensearchUrl;

    @Async
    public void publishUserRegistered(User user, String firstName, String lastName) {
        publish("USER_REGISTERED", Map.of(
                "userId",    user.getId().toString(),
                "email",     user.getEmail(),
                "firstName", firstName,
                "lastName",  lastName,
                "timestamp", Instant.now().toString()
        ), user.getId().toString());
    }

    @Async
    public void publishUserLoggedIn(User user) {
        publish("USER_LOGGED_IN", Map.of(
                "userId",    user.getId().toString(),
                "email",     user.getEmail(),
                "timestamp", Instant.now().toString()
        ), user.getId().toString());
    }

    @Async
    public void publishMfaEnabled(User user) {
        publish("MFA_ENABLED", Map.of(
                "userId",    user.getId().toString(),
                "timestamp", Instant.now().toString()
        ), user.getId().toString());
    }

    private void publish(String eventType, Map<String, Object> payload, String partitionKey) {
        if (kinesisCircuitBreaker.getState() == CircuitBreaker.State.OPEN) {
            log.warn("Kinesis circuit breaker OPEN – dropping event {}", eventType);
            meterRegistry.counter("kinesis.events.dropped",
                    "eventType", eventType, "reason", "circuit_open").increment();
            return;
        }

        // Manual retry — 3 attempts with exponential backoff
        int maxAttempts = 3;
        for (int attempt = 1; attempt <= maxAttempts; attempt++) {
            try {
                kinesisCircuitBreaker.executeRunnable(() -> {
                    try {
                        Map<String, Object> event = Map.of(
                                "eventType", eventType,
                                "source",    "auth-service",
                                "version",   "1.0",
                                "timestamp", Instant.now().toString(),
                                "payload",   payload);
                        byte[] data = objectMapper.writeValueAsBytes(event);
                        kinesisClient.putRecord(PutRecordRequest.builder()
                                .streamName(streamName)
                                .partitionKey(partitionKey)
                                .data(SdkBytes.fromByteArray(data))
                                .build());
                        meterRegistry.counter("kinesis.events.published",
                                "eventType", eventType).increment();
                        log.debug("Published {} to Kinesis", eventType);
                        writeToOpenSearch(eventType, event);
                    } catch (Exception e) {
                        throw new RuntimeException(e);
                    }
                });
                return; // success
            } catch (Exception e) {
                if (attempt == maxAttempts) {
                    meterRegistry.counter("kinesis.events.failed",
                            "eventType", eventType).increment();
                    log.error("Failed to publish {} after {} attempts: {}",
                            eventType, maxAttempts, e.getMessage());
                } else {
                    long delayMs = 500L * (1L << (attempt - 1)); // 500ms, 1s, 2s
                    log.warn("Kinesis publish attempt {}/{} failed, retrying in {}ms",
                            attempt, maxAttempts, delayMs);
                    try { Thread.sleep(delayMs); } catch (InterruptedException ie) {
                        Thread.currentThread().interrupt();
                        return;
                    }
                }
            }
        }
    }

    /** Write event directly to OpenSearch — simulates Firehose delivery locally. */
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
