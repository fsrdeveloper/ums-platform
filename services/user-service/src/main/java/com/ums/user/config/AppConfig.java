package com.ums.user.config;

import org.springframework.beans.factory.annotation.Value;
import org.springframework.cache.annotation.EnableCaching;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.scheduling.annotation.EnableAsync;
import software.amazon.awssdk.auth.credentials.DefaultCredentialsProvider;
import software.amazon.awssdk.regions.Region;
import software.amazon.awssdk.core.Protocol;
import software.amazon.awssdk.services.kinesis.KinesisClient;

import java.net.URI;

@Configuration
@EnableCaching
@EnableAsync
public class AppConfig {

    @Value("${aws.region}")
    private String awsRegion;

    @Value("${AWS_ENDPOINT_URL:}")
    private String awsEndpointUrl;

    @Bean
    public KinesisClient kinesisClient() {
        // Disable CBOR — LocalStack free tier only supports JSON protocol
        System.setProperty("aws.cborEnabled", "false");
        var builder = KinesisClient.builder()
                .region(Region.of(awsRegion));

        if (awsEndpointUrl != null && !awsEndpointUrl.isBlank()) {
            // LocalStack — use static credentials
            builder.endpointOverride(URI.create(awsEndpointUrl))
                   .credentialsProvider(
                       software.amazon.awssdk.auth.credentials.StaticCredentialsProvider.create(
                           software.amazon.awssdk.auth.credentials.AwsBasicCredentials.create("test", "test")));
        } else {
            builder.credentialsProvider(DefaultCredentialsProvider.create());
        }

        return builder.build();
    }
}
