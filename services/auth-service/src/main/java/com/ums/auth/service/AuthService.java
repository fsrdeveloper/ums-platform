package com.ums.auth.service;

import com.ums.auth.dto.request.LoginRequest;
import com.ums.auth.dto.request.RegisterRequest;
import com.ums.auth.dto.response.AuthResponse;
import com.ums.auth.dto.response.MfaSetupResponse;
import com.ums.auth.entity.RefreshToken;
import com.ums.auth.entity.User;
import com.ums.auth.exception.AuthException;
import com.ums.auth.repository.RefreshTokenRepository;
import com.ums.auth.repository.UserRepository;
import dev.samstevens.totp.code.CodeVerifier;
import dev.samstevens.totp.secret.SecretGenerator;
import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.time.Instant;
import java.util.HexFormat;
import java.util.UUID;

@Slf4j
@Service
@RequiredArgsConstructor
public class AuthService {

    private final UserRepository           userRepository;
    private final RefreshTokenRepository   refreshTokenRepository;
    private final JwtService               jwtService;
    private final PasswordEncoder          passwordEncoder;
    private final TokenBlacklistService    tokenBlacklistService;
    private final KinesisEventService      kinesisEventService;
    private final SecretGenerator          totpSecretGenerator;
    private final CodeVerifier             totpCodeVerifier;

    @Value("${jwt.refresh-token-expiry-ms}")
    private long refreshTokenExpiryMs;

    @Transactional
    public AuthResponse register(RegisterRequest request) {
        if (userRepository.existsByEmailIgnoreCase(request.email())) {
            throw new AuthException("Email already registered", "EMAIL_TAKEN");
        }

        // Auth Service owns: email, password_hash, mfa fields ONLY
        // firstName and lastName pass through to Kinesis event and JWT response only
        // They are NOT stored in auth.credentials — profile data lives in users schema
        User user = User.builder()
                .email(request.email().toLowerCase())
                .passwordHash(passwordEncoder.encode(request.password()))
                .status(User.UserStatus.ACTIVE)
                .build();

        user = userRepository.save(user);
        log.info("User registered: {}", user.getId());

        // Publish USER_REGISTERED — User Service consumes this to create the profile
        kinesisEventService.publishUserRegistered(user, request.firstName(), request.lastName());

        return buildAuthResponse(user, request.firstName(), request.lastName(),
                request.userAgent(), request.ipAddress());
    }

    @Transactional
    public AuthResponse login(LoginRequest request) {
        User user = userRepository.findByEmailIgnoreCase(request.email())
                .orElseThrow(() -> new AuthException("Invalid credentials", "INVALID_CREDENTIALS"));

        if (user.getStatus() == User.UserStatus.SUSPENDED) {
            throw new AuthException("Account suspended", "ACCOUNT_SUSPENDED");
        }

        if (!passwordEncoder.matches(request.password(), user.getPasswordHash())) {
            throw new AuthException("Invalid credentials", "INVALID_CREDENTIALS");
        }

        if (user.isMfaEnabled()) {
            if (request.mfaCode() == null || request.mfaCode().isBlank()) {
                throw new AuthException("MFA code required", "MFA_REQUIRED");
            }
            if (!totpCodeVerifier.isValidCode(user.getMfaSecret(), request.mfaCode())) {
                throw new AuthException("Invalid MFA code", "INVALID_MFA_CODE");
            }
        }

        log.info("User logged in: {}", user.getId());
        kinesisEventService.publishUserLoggedIn(user);

        return buildAuthResponse(user,
                "", "",
                request.userAgent(), request.ipAddress());
    }

    @Transactional
    public AuthResponse refresh(String rawRefreshToken, String userAgent, String ipAddress) {
        String tokenHash = hashToken(rawRefreshToken);

        RefreshToken refreshToken = refreshTokenRepository.findByTokenHash(tokenHash)
                .orElseThrow(() -> new AuthException("Invalid refresh token", "INVALID_TOKEN"));

        if (!refreshToken.isValid()) {
            throw new AuthException("Refresh token expired or revoked", "TOKEN_EXPIRED");
        }

        refreshToken.setRevoked(true);
        refreshTokenRepository.save(refreshToken);

        User user = refreshToken.getUser();
        // firstName/lastName not stored in auth schema — they live in user_profiles
        return buildAuthResponse(user, "", "", userAgent, ipAddress);
    }

    @Transactional
    public void logout(String userId, String accessToken) {
        UUID uid = UUID.fromString(userId);
        refreshTokenRepository.revokeAllByUserId(uid);
        tokenBlacklistService.blacklist(accessToken);
        log.info("User logged out: {}", userId);
    }

    @Transactional
    public MfaSetupResponse setupMfa(UUID userId) {
        User user = userRepository.findById(userId)
                .orElseThrow(() -> new AuthException("User not found", "USER_NOT_FOUND"));

        String secret = totpSecretGenerator.generate();
        user.setMfaSecret(secret);
        userRepository.save(user);

        String otpAuthUrl = "otpauth://totp/UMS:" + user.getEmail()
                + "?secret=" + secret + "&issuer=UMS&algorithm=SHA1&digits=6&period=30";

        return new MfaSetupResponse(secret, otpAuthUrl);
    }

    @Transactional
    public void confirmMfa(UUID userId, String code) {
        User user = userRepository.findById(userId)
                .orElseThrow(() -> new AuthException("User not found", "USER_NOT_FOUND"));

        if (!totpCodeVerifier.isValidCode(user.getMfaSecret(), code)) {
            throw new AuthException("Invalid MFA code", "INVALID_MFA_CODE");
        }

        user.setMfaEnabled(true);
        userRepository.save(user);
        log.info("MFA enabled for user: {}", userId);
    }

    private AuthResponse buildAuthResponse(
            User user, String firstName, String lastName,
            String userAgent, String ipAddress) {

        String accessToken = jwtService.generateAccessToken(user);

        String rawRefreshToken = UUID.randomUUID().toString();
        RefreshToken refreshToken = RefreshToken.builder()
                .user(user)
                .tokenHash(hashToken(rawRefreshToken))
                .expiresAt(Instant.now().plusMillis(refreshTokenExpiryMs))
                .userAgent(userAgent)
                .ipAddress(ipAddress)
                .build();
        refreshTokenRepository.save(refreshToken);

        String fullName = (firstName + " " + lastName).trim();

        return new AuthResponse(
                accessToken,
                rawRefreshToken,
                user.getId().toString(),
                user.getEmail(),
                fullName,
                user.isMfaEnabled()
        );
    }

    private String hashToken(String token) {
        try {
            MessageDigest digest = MessageDigest.getInstance("SHA-256");
            byte[] hash = digest.digest(token.getBytes(StandardCharsets.UTF_8));
            return HexFormat.of().formatHex(hash);
        } catch (NoSuchAlgorithmException e) {
            throw new IllegalStateException("SHA-256 not available", e);
        }
    }
}
