package com.ums.auth.controller;

import com.ums.auth.dto.request.LoginRequest;
import com.ums.auth.dto.request.RegisterRequest;
import com.ums.auth.dto.response.AuthResponse;
import com.ums.auth.dto.response.MfaSetupResponse;
import com.ums.auth.service.AuthService;
import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.tags.Tag;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.validation.Valid;
import lombok.RequiredArgsConstructor;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.*;

import java.util.Map;
import java.util.UUID;

@RestController
@RequestMapping("/v1/auth")
@RequiredArgsConstructor
@Tag(name = "Authentication", description = "Login, register, token management, MFA")
public class AuthController {

    private final AuthService authService;

    @PostMapping("/register")
    @Operation(summary = "Register a new user")
    public ResponseEntity<AuthResponse> register(
            @Valid @RequestBody RegisterRequest request,
            HttpServletRequest httpRequest) {

        RegisterRequest enriched = new RegisterRequest(
                request.email(), request.password(),
                request.firstName(), request.lastName(),
                httpRequest.getHeader("User-Agent"),
                httpRequest.getRemoteAddr()
        );
        return ResponseEntity.status(HttpStatus.CREATED).body(authService.register(enriched));
    }

    @PostMapping("/login")
    @Operation(summary = "Authenticate and receive tokens")
    public ResponseEntity<AuthResponse> login(
            @Valid @RequestBody LoginRequest request,
            HttpServletRequest httpRequest) {

        LoginRequest enriched = new LoginRequest(
                request.email(), request.password(), request.mfaCode(),
                httpRequest.getHeader("User-Agent"),
                httpRequest.getRemoteAddr()
        );
        return ResponseEntity.ok(authService.login(enriched));
    }

    @PostMapping("/refresh")
    @Operation(summary = "Rotate refresh token and issue new access token")
    public ResponseEntity<AuthResponse> refresh(
            @RequestBody Map<String, String> body,
            HttpServletRequest httpRequest) {

        return ResponseEntity.ok(authService.refresh(
                body.get("refreshToken"),
                httpRequest.getHeader("User-Agent"),
                httpRequest.getRemoteAddr()
        ));
    }

    @PostMapping("/logout")
    @Operation(summary = "Revoke all tokens for the current session")
    public ResponseEntity<Void> logout(
            @AuthenticationPrincipal String userId,
            @RequestHeader("Authorization") String authHeader) {

        String token = authHeader.substring(7);
        authService.logout(userId, token);
        return ResponseEntity.noContent().build();
    }

    @PostMapping("/mfa/setup")
    @Operation(summary = "Generate TOTP secret and QR code URL")
    public ResponseEntity<MfaSetupResponse> setupMfa(
            @AuthenticationPrincipal String userId) {

        return ResponseEntity.ok(authService.setupMfa(UUID.fromString(userId)));
    }

    @PostMapping("/mfa/confirm")
    @Operation(summary = "Confirm and enable MFA with a TOTP code")
    public ResponseEntity<Void> confirmMfa(
            @AuthenticationPrincipal String userId,
            @RequestBody Map<String, String> body) {

        authService.confirmMfa(UUID.fromString(userId), body.get("code"));
        return ResponseEntity.noContent().build();
    }
}
