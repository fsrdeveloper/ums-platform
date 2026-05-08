package com.ums.user;

import io.jsonwebtoken.Jwts;
import io.jsonwebtoken.io.Decoders;
import io.jsonwebtoken.security.Keys;

import java.util.Date;
import java.util.List;
import java.util.UUID;

/**
 * Generates short-lived JWT tokens for integration tests.
 * Uses the same secret configured in application.yml (test profile).
 */
public class TestTokenHelper {

    private static final String SECRET =
            "change-me-in-production-must-be-at-least-256-bits-long";

    private static final javax.crypto.SecretKey KEY = Keys.hmacShaKeyFor(
            Decoders.BASE64.decode(
                    java.util.Base64.getEncoder().encodeToString(SECRET.getBytes())));

    public static String adminToken() {
        return buildToken(UUID.randomUUID(), List.of("ROLE_ADMIN"),
                List.of("users:read", "users:write", "users:delete", "roles:assign", "audit:read"));
    }

    public static String memberToken(UUID userId) {
        return buildToken(userId, List.of("ROLE_MEMBER"), List.of("users:read"));
    }

    private static String buildToken(UUID userId, List<String> roles, List<String> authorities) {
        return Jwts.builder()
                .subject(userId.toString())
                .issuer("ums-auth-service")
                .issuedAt(new Date())
                .expiration(new Date(System.currentTimeMillis() + 900_000))
                .claim("roles", roles)
                .claim("authorities", authorities)
                .signWith(KEY)
                .compact();
    }
}
