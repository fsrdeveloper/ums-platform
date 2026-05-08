package com.ums.auth.service;

import com.ums.auth.entity.User;
import io.jsonwebtoken.Claims;
import io.jsonwebtoken.JwtException;
import io.jsonwebtoken.Jwts;
import io.jsonwebtoken.io.Decoders;
import io.jsonwebtoken.security.Keys;
import lombok.extern.slf4j.Slf4j;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Service;

import javax.crypto.SecretKey;
import java.util.Base64;
import java.util.*;

/**
 * Generates and validates JWT access tokens.
 *
 * Token claims:
 *  - sub:         userId (UUID)
 *  - email:       user email
 *  - role:        ADMIN | MEMBER | VIEWER
 *  - roles:       [ROLE_ADMIN] etc — Spring Security role prefix
 *  - authorities: [users:read, teams:write, ...] — permission set for role
 *  - mfaEnabled:  boolean
 *
 * Permissions are embedded at token issuance based on the user's role.
 * This avoids a cross-service call on every request while keeping
 * the permission model consistent with the users schema.
 *
 * When a user's role changes, they must re-login to get a new token
 * with updated claims. Refresh token rotation handles this naturally.
 */
@Slf4j
@Service
public class JwtService {

    // Permission sets per role — mirrors the role_permissions seeded in
    // users schema V2 migration
    private static final Map<String, List<String>> ROLE_PERMISSIONS = Map.of(
        "ADMIN",  List.of(
            "users:read",  "users:write",  "users:delete",
            "teams:read",  "teams:write",  "teams:delete",
            "audit:read",  "roles:assign"),
        "MEMBER", List.of(
            "users:read",
            "teams:read",  "teams:write"),
        "VIEWER", List.of(
            "users:read",
            "teams:read")
    );

    private final SecretKey signingKey;
    private final long      accessTokenExpiryMs;
    private final String    issuer;

    public JwtService(
            @Value("${jwt.secret}") String secret,
            @Value("${jwt.access-token-expiry-ms}") long accessTokenExpiryMs,
            @Value("${jwt.issuer}") String issuer) {
        this.signingKey = Keys.hmacShaKeyFor(Decoders.BASE64.decode(
                Base64.getEncoder().encodeToString(secret.getBytes())));
        this.accessTokenExpiryMs = accessTokenExpiryMs;
        this.issuer = issuer;
    }

    public String generateAccessToken(User user) {
        String role = user.getRole() != null ? user.getRole() : "MEMBER";
        List<String> permissions = ROLE_PERMISSIONS.getOrDefault(role, ROLE_PERMISSIONS.get("MEMBER"));

        log.debug("Issuing JWT for userId={} role={} permissions={}", user.getId(), role, permissions);

        return Jwts.builder()
                .subject(user.getId().toString())
                .issuer(issuer)
                .issuedAt(new Date())
                .expiration(new Date(System.currentTimeMillis() + accessTokenExpiryMs))
                .claim("email",       user.getEmail())
                .claim("mfaEnabled",  user.isMfaEnabled())
                .claim("role",        role)
                .claim("roles",       List.of("ROLE_" + role))
                .claim("authorities", permissions)
                .signWith(signingKey)
                .compact();
    }

    public Claims validateAndExtract(String token) {
        return Jwts.parser()
                .verifyWith(signingKey)
                .requireIssuer(issuer)
                .build()
                .parseSignedClaims(token)
                .getPayload();
    }

    public UUID extractUserId(String token) {
        return UUID.fromString(validateAndExtract(token).getSubject());
    }

    public boolean isValid(String token) {
        try {
            validateAndExtract(token);
            return true;
        } catch (JwtException | IllegalArgumentException e) {
            log.debug("JWT validation failed: {}", e.getMessage());
            return false;
        }
    }

    /**
     * Returns a JWKS document with the current signing key.
     * For HMAC (HS384) the "key" is the symmetric secret — in production
     * you would use RSA/EC and expose only the public key here.
     * This implementation exposes the key ID and algorithm so consumers
     * can identify which key was used for verification.
     */
    public Map<String, Object> getJwks() {
        return Map.of("keys", List.of(Map.of(
            "kty", "oct",
            "use", "sig",
            "alg", "HS384",
            "kid", "ums-signing-key-v1"
        )));
    }
}
