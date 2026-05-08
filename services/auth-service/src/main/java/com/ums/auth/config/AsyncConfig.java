package com.ums.auth.config;

import lombok.extern.slf4j.Slf4j;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.context.event.ContextClosedEvent;
import org.springframework.context.event.EventListener;
import org.springframework.scheduling.concurrent.ThreadPoolTaskExecutor;

import java.util.concurrent.Executor;

@Slf4j
@Configuration
public class AsyncConfig {

    /**
     * Named thread pool for @Async Kinesis publishing.
     * Sized to allow 10 concurrent event publishes without blocking request threads.
     * Graceful shutdown waits up to 30s for in-flight events to complete.
     */
    @Bean(name = "kinesisTaskExecutor")
    public Executor kinesisTaskExecutor() {
        ThreadPoolTaskExecutor executor = new ThreadPoolTaskExecutor();
        executor.setCorePoolSize(5);
        executor.setMaxPoolSize(10);
        executor.setQueueCapacity(100);
        executor.setThreadNamePrefix("kinesis-");
        executor.setWaitForTasksToCompleteOnShutdown(true);
        executor.setAwaitTerminationSeconds(30);
        executor.initialize();
        return executor;
    }

    @EventListener(ContextClosedEvent.class)
    public void onContextClosed() {
        log.info("Application shutting down – waiting for in-flight async tasks to complete");
    }
}
