package com.ums.auth.config;

import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import org.springframework.boot.actuate.health.Health;
import org.springframework.boot.actuate.health.HealthIndicator;
import org.springframework.data.redis.core.StringRedisTemplate;
import org.springframework.stereotype.Component;
import software.amazon.awssdk.services.kinesis.KinesisClient;
import software.amazon.awssdk.services.kinesis.model.DescribeStreamSummaryRequest;

import javax.sql.DataSource;
import java.sql.Connection;

@Slf4j
public class HealthIndicators {

    @Component("kinesisHealth")
    @RequiredArgsConstructor
    public static class KinesisHealthIndicator implements HealthIndicator {
        private final KinesisClient kinesisClient;

        @org.springframework.beans.factory.annotation.Value("${aws.kinesis.stream-name}")
        private String streamName;

        @Override
        public Health health() {
            try {
                var summary = kinesisClient.describeStreamSummary(
                        DescribeStreamSummaryRequest.builder().streamName(streamName).build());
                String status = summary.streamDescriptionSummary().streamStatusAsString();
                return "ACTIVE".equals(status)
                        ? Health.up().withDetail("stream", streamName).withDetail("status", status).build()
                        : Health.down().withDetail("stream", streamName).withDetail("status", status).build();
            } catch (Exception e) {
                return Health.down().withDetail("error", e.getMessage()).build();
            }
        }
    }

    @Component("redisHealth")
    @RequiredArgsConstructor
    public static class RedisHealthIndicator implements HealthIndicator {
        private final StringRedisTemplate redisTemplate;

        @Override
        public Health health() {
            try {
                String pong = redisTemplate.getConnectionFactory()
                        .getConnection().ping();
                return "PONG".equals(pong)
                        ? Health.up().withDetail("ping", "PONG").build()
                        : Health.down().withDetail("ping", pong).build();
            } catch (Exception e) {
                return Health.down().withDetail("error", e.getMessage()).build();
            }
        }
    }

    @Component("databaseHealth")
    @RequiredArgsConstructor
    public static class DatabaseHealthIndicator implements HealthIndicator {
        private final DataSource dataSource;

        @Override
        public Health health() {
            try (Connection conn = dataSource.getConnection()) {
                boolean valid = conn.isValid(2);
                return valid
                        ? Health.up().withDetail("database", "PostgreSQL").build()
                        : Health.down().withDetail("database", "connection invalid").build();
            } catch (Exception e) {
                return Health.down().withDetail("error", e.getMessage()).build();
            }
        }
    }
}
