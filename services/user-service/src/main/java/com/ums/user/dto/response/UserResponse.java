package com.ums.user.dto.response;

import java.time.Instant;
import java.util.Set;
import java.util.UUID;

public record UserResponse(
        UUID id,
        String email,
        String firstName,
        String lastName,
        String fullName,
        String phone,
        String avatarUrl,
        String status,
        Set<RoleResponse> roles,
        Instant createdAt,
        Instant updatedAt
) {}
