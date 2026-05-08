package com.ums.user.controller;

import com.ums.user.dto.request.CreateUserRequest;
import com.ums.user.dto.request.UpdateUserRequest;
import com.ums.user.dto.response.RoleResponse;
import com.ums.user.dto.response.UserResponse;
import com.ums.user.service.UserService;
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
import org.springframework.web.bind.annotation.PatchMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

import java.util.Map;
import java.util.Set;
import java.util.UUID;

@RestController
@RequestMapping("/v1/users")
@RequiredArgsConstructor
@Tag(name = "Users", description = "User management – CRUD, roles, status")
public class UserController {

    private final UserService userService;

    @GetMapping
    @Operation(summary = "List all users (paginated, searchable)")
    @PreAuthorize("hasAuthority('users:read')")
    public ResponseEntity<Page<UserResponse>> listUsers(
            @RequestParam(required = false) String query,
            @PageableDefault(size = 20, sort = "createdAt") Pageable pageable) {
        return ResponseEntity.ok(userService.listUsers(query, pageable));
    }

    @PostMapping
    @Operation(summary = "Create a new user")
    @PreAuthorize("hasAuthority('users:write')")
    public ResponseEntity<UserResponse> createUser(
            @Valid @RequestBody CreateUserRequest request,
            @AuthenticationPrincipal String currentUserId) {
        return ResponseEntity.status(HttpStatus.CREATED)
                .body(userService.createUser(request, UUID.fromString(currentUserId)));
    }

    @GetMapping("/{id}")
    @Operation(summary = "Get a user by ID")
    @PreAuthorize("hasAuthority('users:read') or #id.toString() == authentication.principal")
    public ResponseEntity<UserResponse> getUser(@PathVariable UUID id) {
        return ResponseEntity.ok(userService.getUser(id));
    }

    @PatchMapping("/{id}")
    @Operation(summary = "Partially update a user")
    @PreAuthorize("hasAuthority('users:write') or #id.toString() == authentication.principal")
    public ResponseEntity<UserResponse> updateUser(
            @PathVariable UUID id,
            @Valid @RequestBody UpdateUserRequest request,
            @AuthenticationPrincipal String currentUserId) {
        return ResponseEntity.ok(userService.updateUser(id, request, UUID.fromString(currentUserId)));
    }

    @DeleteMapping("/{id}")
    @Operation(summary = "Soft-delete a user")
    @PreAuthorize("hasAuthority('users:delete')")
    public ResponseEntity<Void> deleteUser(
            @PathVariable UUID id,
            @AuthenticationPrincipal String currentUserId) {
        userService.deleteUser(id, UUID.fromString(currentUserId));
        return ResponseEntity.noContent().build();
    }

    @GetMapping("/{id}/roles")
    @Operation(summary = "List roles assigned to a user")
    @PreAuthorize("hasAuthority('users:read')")
    public ResponseEntity<Set<RoleResponse>> getRoles(@PathVariable UUID id) {
        return ResponseEntity.ok(userService.getUser(id).roles());
    }

    @PostMapping("/{id}/roles")
    @Operation(summary = "Assign a role to a user")
    @PreAuthorize("hasAuthority('roles:assign')")
    public ResponseEntity<Set<RoleResponse>> assignRole(
            @PathVariable UUID id,
            @RequestBody Map<String, String> body,
            @AuthenticationPrincipal String currentUserId) {
        return ResponseEntity.ok(
                userService.assignRole(id, body.getOrDefault("roleName", body.get("role")), UUID.fromString(currentUserId)));
    }

    @DeleteMapping("/{id}/roles/{roleName}")
    @Operation(summary = "Revoke a role from a user")
    @PreAuthorize("hasAuthority('roles:assign')")
    public ResponseEntity<Set<RoleResponse>> revokeRole(
            @PathVariable UUID id,
            @PathVariable String roleName,
            @AuthenticationPrincipal String currentUserId) {
        return ResponseEntity.ok(
                userService.revokeRole(id, roleName, UUID.fromString(currentUserId)));
    }

    @PostMapping("/{id}/suspend")
    @Operation(summary = "Suspend a user account")
    @PreAuthorize("hasAuthority('users:write')")
    public ResponseEntity<Void> suspendUser(
            @PathVariable UUID id,
            @AuthenticationPrincipal String currentUserId) {
        userService.suspendUser(id, UUID.fromString(currentUserId));
        return ResponseEntity.noContent().build();
    }

    @PostMapping("/{id}/activate")
    @Operation(summary = "Reactivate a suspended user")
    @PreAuthorize("hasAuthority('users:write')")
    public ResponseEntity<Void> activateUser(
            @PathVariable UUID id,
            @AuthenticationPrincipal String currentUserId) {
        userService.activateUser(id, UUID.fromString(currentUserId));
        return ResponseEntity.noContent().build();
    }
}
