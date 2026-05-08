package com.ums.team.dto.response;
import java.time.Instant;
import java.util.UUID;
public record TeamMemberResponse(UUID id, UUID userId, String role, Instant joinedAt) {}
