package com.ums.auth.controller;

import com.ums.auth.service.JwtService;
import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.tags.Tag;
import lombok.RequiredArgsConstructor;
import org.springframework.http.MediaType;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RestController;

import java.util.Map;

/**
 * Exposes the JSON Web Key Set (JWKS) endpoint.
 *
 * Other services can fetch the public key from this endpoint to validate
 * JWT signatures without sharing the signing secret. This enables
 * zero-downtime key rotation: add a new key alongside the old one,
 * wait one TTL cycle (15 min), then remove the old key.
 *
 * URL: GET /.well-known/jwks.json
 */
@RestController
@RequiredArgsConstructor
@Tag(name = "JWKS", description = "JSON Web Key Set for JWT signature verification")
public class JwksController {

    private final JwtService jwtService;

    @GetMapping(value = "/.well-known/jwks.json", produces = MediaType.APPLICATION_JSON_VALUE)
    @Operation(summary = "Return the JSON Web Key Set for JWT verification")
    public Map<String, Object> jwks() {
        return jwtService.getJwks();
    }
}
