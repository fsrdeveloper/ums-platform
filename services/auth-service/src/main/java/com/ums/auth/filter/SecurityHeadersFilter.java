package com.ums.auth.filter;

import jakarta.servlet.FilterChain;
import jakarta.servlet.ServletException;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import org.springframework.lang.NonNull;
import org.springframework.stereotype.Component;
import org.springframework.web.filter.OncePerRequestFilter;

import java.io.IOException;

/**
 * Adds OWASP-recommended security headers to every response.
 */
@Component
public class SecurityHeadersFilter extends OncePerRequestFilter {

    @Override
    protected void doFilterInternal(
            @NonNull HttpServletRequest request,
            @NonNull HttpServletResponse response,
            @NonNull FilterChain filterChain) throws ServletException, IOException {

        // Prevent MIME-type sniffing
        response.setHeader("X-Content-Type-Options", "nosniff");
        // Prevent clickjacking
        response.setHeader("X-Frame-Options", "DENY");
        // Force HTTPS for 1 year, include subdomains
        response.setHeader("Strict-Transport-Security", "max-age=31536000; includeSubDomains; preload");
        // Restrict referrer info
        response.setHeader("Referrer-Policy", "strict-origin-when-cross-origin");
        // CSP – APIs don't serve HTML but this blocks any unexpected rendering
        response.setHeader("Content-Security-Policy", "default-src 'none'; frame-ancestors 'none'");
        // Disable caching for API responses
        response.setHeader("Cache-Control", "no-store");
        response.setHeader("Pragma", "no-cache");
        // Remove server fingerprinting
        response.setHeader("Server", "");

        filterChain.doFilter(request, response);
    }
}
