package com.ums.auth.config;

import io.github.resilience4j.circuitbreaker.CircuitBreaker;
import io.github.resilience4j.circuitbreaker.CircuitBreakerConfig;
import io.github.resilience4j.circuitbreaker.CircuitBreakerRegistry;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import software.amazon.awssdk.services.kinesis.model.ResourceNotFoundException;

import java.time.Duration;

@Configuration
public class ResilienceConfig {

    /**
     * Circuit breaker wrapping Kinesis PutRecord calls.
     * Opens after 5 consecutive failures, half-opens after 30s,
     * closes again after 3 successful calls in half-open state.
     * Auth operations are never blocked by a Kinesis outage.
     */
    @Bean
    public CircuitBreaker kinesisCircuitBreaker() {
        CircuitBreakerConfig config = CircuitBreakerConfig.custom()
                .failureRateThreshold(80)
                .slowCallRateThreshold(80)
                .slowCallDurationThreshold(Duration.ofSeconds(5))
                .waitDurationInOpenState(Duration.ofSeconds(5))  // recover fast locally
                .permittedNumberOfCallsInHalfOpenState(3)
                .slidingWindowSize(10)
                .minimumNumberOfCalls(8)
                .recordExceptions(Exception.class)
                .ignoreExceptions(ResourceNotFoundException.class) // stream not ready yet
                .build();

        return CircuitBreakerRegistry.of(config).circuitBreaker("kinesis");
    }
}
