package com.ums.auth.config;

import dev.samstevens.totp.code.CodeGenerator;
import dev.samstevens.totp.code.CodeVerifier;
import dev.samstevens.totp.code.DefaultCodeGenerator;
import dev.samstevens.totp.code.DefaultCodeVerifier;
import dev.samstevens.totp.code.HashingAlgorithm;
import dev.samstevens.totp.secret.DefaultSecretGenerator;
import dev.samstevens.totp.secret.SecretGenerator;
import dev.samstevens.totp.time.SystemTimeProvider;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import software.amazon.awssdk.auth.credentials.DefaultCredentialsProvider;
import software.amazon.awssdk.regions.Region;
import software.amazon.awssdk.core.Protocol;
import software.amazon.awssdk.services.kinesis.KinesisClient;

import java.net.URI;

@Configuration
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
            builder.endpointOverride(URI.create(awsEndpointUrl))
                   .credentialsProvider(
                       software.amazon.awssdk.auth.credentials.StaticCredentialsProvider.create(
                           software.amazon.awssdk.auth.credentials.AwsBasicCredentials.create("test", "test")));
        } else {
            builder.credentialsProvider(DefaultCredentialsProvider.create());
        }

        return builder.build();
    }

    @Bean
    public SecretGenerator totpSecretGenerator() {
        return new DefaultSecretGenerator(32);
    }

    @Bean
    public CodeVerifier totpCodeVerifier() {
        CodeGenerator generator = new DefaultCodeGenerator(HashingAlgorithm.SHA1);
        return new DefaultCodeVerifier(generator, new SystemTimeProvider());
    }
}
