package com.ums.team.controller;

import com.ums.team.dto.request.AddMemberRequest;
import com.ums.team.dto.request.CreateTeamRequest;
import com.ums.team.dto.response.TeamMemberResponse;
import com.ums.team.dto.response.TeamResponse;
import com.ums.team.service.TeamService;
import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.tags.Tag;
import jakarta.validation.Valid;
import lombok.RequiredArgsConstructor;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.Pageable;
import org.springframework.data.web.PageableDefault;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

import java.util.List;
import java.util.UUID;

@RestController
@RequestMapping("/v1/teams")
@RequiredArgsConstructor
@Tag(name = "Teams", description = "Team management")
public class TeamController {

    private final TeamService teamService;

    @GetMapping
    @Operation(summary = "List all active teams")
    @PreAuthorize("hasAuthority('teams:read')")
    public ResponseEntity<Page<TeamResponse>> listTeams(
            @PageableDefault(size = 20) Pageable pageable) {
        return ResponseEntity.ok(teamService.listTeams(pageable));
    }

    @GetMapping("/my")
    @Operation(summary = "List teams the current user belongs to")
    @PreAuthorize("isAuthenticated()")
    public ResponseEntity<Page<TeamResponse>> myTeams(
            @AuthenticationPrincipal String userId,
            @PageableDefault(size = 20) Pageable pageable) {
        return ResponseEntity.ok(teamService.listMyTeams(UUID.fromString(userId), pageable));
    }

    @PostMapping
    @Operation(summary = "Create a team")
    @PreAuthorize("hasAuthority('teams:write')")
    public ResponseEntity<TeamResponse> createTeam(
            @Valid @RequestBody CreateTeamRequest request,
            @AuthenticationPrincipal String userId) {
        return ResponseEntity.status(HttpStatus.CREATED)
                .body(teamService.createTeam(request, UUID.fromString(userId)));
    }

    @GetMapping("/{id}")
    @Operation(summary = "Get a team by ID")
    @PreAuthorize("hasAuthority('teams:read')")
    public ResponseEntity<TeamResponse> getTeam(@PathVariable UUID id) {
        return ResponseEntity.ok(teamService.getTeam(id));
    }

    @DeleteMapping("/{id}")
    @Operation(summary = "Archive a team")
    @PreAuthorize("hasAuthority('teams:delete')")
    public ResponseEntity<Void> archiveTeam(
            @PathVariable UUID id,
            @AuthenticationPrincipal String userId) {
        teamService.archiveTeam(id, UUID.fromString(userId));
        return ResponseEntity.noContent().build();
    }

    @GetMapping("/{id}/members")
    @Operation(summary = "List members of a team")
    @PreAuthorize("hasAuthority('teams:read')")
    public ResponseEntity<List<TeamMemberResponse>> getMembers(
            @PathVariable UUID id) {
        return ResponseEntity.ok(teamService.getMembers(id));
    }

    @PostMapping("/{id}/members")
    @Operation(summary = "Add a member to a team")
    @PreAuthorize("hasAuthority('teams:write')")
    public ResponseEntity<TeamMemberResponse> addMember(
            @PathVariable UUID id,
            @Valid @RequestBody AddMemberRequest request,
            @AuthenticationPrincipal String userId) {
        return ResponseEntity.status(HttpStatus.CREATED)
                .body(teamService.addMember(id, request, UUID.fromString(userId)));
    }

    @DeleteMapping("/{id}/members/{userId}")
    @Operation(summary = "Remove a member from a team")
    @PreAuthorize("hasAuthority('teams:write')")
    public ResponseEntity<Void> removeMember(
            @PathVariable UUID id,
            @PathVariable UUID userId,
            @AuthenticationPrincipal String currentUserId) {
        teamService.removeMember(id, userId, UUID.fromString(currentUserId));
        return ResponseEntity.noContent().build();
    }
}
