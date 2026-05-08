package com.ums.auth.config;

import lombok.extern.slf4j.Slf4j;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.boot.context.event.ApplicationStartedEvent;
import org.springframework.context.annotation.Profile;
import org.springframework.context.event.EventListener;
import org.springframework.stereotype.Component;
import software.amazon.awssdk.regions.Region;
import software.amazon.awssdk.services.secretsmanager.SecretsManagerClient;
import software.amazon.awssdk.services.secretsmanager.model.GetSecretValueRequest;

import java.net.URI;

/**
 * Validates required secrets are present at startup — production only.
 * Skipped when AWS_ENDPOINT_URL is set (i.e. LocalStack / local dev).
 */
@Slf4j
@Component
@Profile("prod")
public class SecretsValidation {

    @Value("${aws.region}")
    private String awsRegion;

    @Value("${secrets.manager.secret-id:ums/auth-service/prod}")
    private String secretId;

    @Value("${AWS_ENDPOINT_URL:}")
    private String awsEndpointUrl;

    @EventListener(ApplicationStartedEvent.class)
    public void validateSecrets() {
        // Skip validation when running locally with LocalStack
        if (awsEndpointUrl != null && !awsEndpointUrl.isBlank()) {
            log.info("Local environment detected (AWS_ENDPOINT_URL set) – skipping secrets validation");
            return;
        }

        log.info("Validating Secrets Manager access for secret: {}", secretId);
        try {
            SecretsManagerClient client = SecretsManagerClient.builder()
                    .region(Region.of(awsRegion))
                    .build();

            client.getSecretValue(
                    GetSecretValueRequest.builder().secretId(secretId).build());

            log.info("Secrets validation passed");
        } catch (Exception e) {
            log.error("Secrets validation failed: {}", e.getMessage());
            throw new IllegalStateException(
                    "Cannot start without valid secrets: " + e.getMessage(), e);
        }
    }
}
