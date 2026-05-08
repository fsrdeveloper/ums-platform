package com.ums.user.dto.request;

import jakarta.validation.constraints.Size;

// All fields optional – supports partial PATCH updates
public record UpdateUserRequest(
        @Size(max = 100) String firstName,
        @Size(max = 100) String lastName,
        @Size(max = 30)  String phone,
        @Size(max = 500) String avatarUrl
) {}
