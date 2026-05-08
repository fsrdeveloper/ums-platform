package com.ums.auth.dto.response;

public record MfaSetupResponse(
        String secret,
        String otpAuthUrl
) {}
