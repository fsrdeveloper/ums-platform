package com.ums.auth.dto.response;

public record AuthResponse(
        String accessToken,
        String refreshToken,
        String userId,
        String email,
        String fullName,
        boolean mfaEnabled
) {}
