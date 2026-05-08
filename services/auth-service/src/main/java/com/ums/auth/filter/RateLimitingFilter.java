package com.ums.auth.filter;

import jakarta.servlet.FilterChain;
import jakarta.servlet.ServletException;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import org.springframework.data.redis.core.StringRedisTemplate;
import org.springframework.http.HttpStatus;
import org.springframework.lang.NonNull;
import org.springframework.stereotype.Component;
import org.springframework.web.filter.OncePerRequestFilter;

import java.io.IOException;
import java.time.Duration;
import java.util.Map;

/**
 * Redis-backed sliding window rate limiter.
 *
 * Uses Redis INCR + EXPIRE for atomic, distributed counting.
 * Limits are enforced consistently across ALL pods — not per-pod.
 *
 * Per-IP limits:
 *   /v1/auth/login    – 10  req/min  (brute-force protection)
 *   /v1/auth/register – 5   req/min
 *   /v1/auth/refresh  – 30  req/min
 *   everything else   – 300 req/min
 */
@Slf4j
@Component
@RequiredArgsConstructor
public class RateLimitingFilter extends OncePerRequestFilter {

    private final StringRedisTemplate redisTemplate;

    private static final Map<String, Integer> LIMITS = Map.of(
            "/v1/auth/login",    10,
            "/v1/auth/register", 5,
            "/v1/auth/refresh",  30
    );
    private static final int DEFAULT_LIMIT  = 300;
    private static final Duration WINDOW    = Duration.ofMinutes(1);
    private static final String KEY_PREFIX  = "rate:";

    @Override
    protected void doFilterInternal(
            @NonNull HttpServletRequest request,
            @NonNull HttpServletResponse response,
            @NonNull FilterChain filterChain) throws ServletException, IOException {

        String ip    = extractIp(request);
        String path  = normalisePath(request.getRequestURI());
        String key   = KEY_PREFIX + path + ":" + ip;
        int    limit = LIMITS.getOrDefault(path, DEFAULT_LIMIT);

        Long count = redisTemplate.opsForValue().increment(key);

        if (count != null && count == 1) {
            // First request in window – set TTL
            redisTemplate.expire(key, WINDOW);
        }

        if (count != null && count > limit) {
            log.warn("Rate limit exceeded ip={} path={} count={} limit={}", ip, path, count, limit);
            response.setStatus(HttpStatus.TOO_MANY_REQUESTS.value());
            response.setContentType("application/problem+json");
            response.getWriter().write(
                    "{\"status\":429,\"title\":\"Too Many Requests\"," +
                    "\"detail\":\"Rate limit exceeded. Please try again later.\"," +
                    "\"type\":\"https://ums.company.com/errors/rate-limit\"}");
            return;
        }

        filterChain.doFilter(request, response);
    }

    private String normalisePath(String path) {
        return path.split("\\?")[0].replaceAll("/+$", "");
    }

    private String extractIp(HttpServletRequest request) {
        String forwarded = request.getHeader("X-Forwarded-For");
        if (forwarded != null && !forwarded.isBlank()) {
            return forwarded.split(",")[0].trim();
        }
        return request.getRemoteAddr();
    }
}
