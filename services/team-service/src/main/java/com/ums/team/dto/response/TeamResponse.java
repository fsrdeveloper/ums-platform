package com.ums.team.dto.response;
import java.time.Instant;
import java.util.UUID;
public record TeamResponse(UUID id, String name, String description, UUID ownerId, String status, int maxMembers, long memberCount, Instant createdAt, Instant updatedAt) {}
