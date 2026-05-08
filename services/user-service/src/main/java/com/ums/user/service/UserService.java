package com.ums.user.service;

import com.ums.user.dto.request.CreateUserRequest;
import com.ums.user.dto.request.UpdateUserRequest;
import com.ums.user.dto.response.RoleResponse;
import com.ums.user.dto.response.UserResponse;
import com.ums.user.entity.Role;
import com.ums.user.entity.User;
import com.ums.user.exception.UserException;
import com.ums.user.mapper.UserMapper;
import com.ums.user.repository.RoleRepository;
import com.ums.user.repository.UserRepository;
import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.Pageable;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.util.Set;
import java.util.UUID;
import java.util.stream.Collectors;

@Slf4j
@Service
@RequiredArgsConstructor
public class UserService {

    private final UserRepository     userRepository;
    private final RoleRepository     roleRepository;
    private final UserMapper         userMapper;
    private final KinesisEventService kinesisEventService;

    @Transactional
    public UserResponse createUser(CreateUserRequest request, UUID createdBy) {
        if (userRepository.existsByEmailIgnoreCase(request.email())) {
            throw new UserException("Email already in use", "EMAIL_TAKEN");
        }

        Role memberRole = roleRepository.findByName("MEMBER")
                .orElseThrow(() -> new IllegalStateException("MEMBER role not found"));

        User user = User.builder()
                .email(request.email().toLowerCase())
                .firstName(request.firstName())
                .lastName(request.lastName())
                .phone(request.phone())
                .status(User.UserStatus.ACTIVE)
                .createdBy(createdBy)
                .build();
        user.getRoles().add(memberRole);

        user = userRepository.save(user);
        log.info("User created: {} by {}", user.getId(), createdBy);
        kinesisEventService.publishUserCreated(user, createdBy);

        return userMapper.toResponse(user);
    }

    @Transactional(readOnly = true)
    public UserResponse getUser(UUID id) {
        return userMapper.toResponse(findActiveUser(id));
    }

    @Transactional(readOnly = true)
    public Page<UserResponse> listUsers(String query, Pageable pageable) {
        Page<User> users = (query != null && !query.isBlank())
                ? userRepository.search(query, pageable)
                : userRepository.findAllActive(pageable);
        return users.map(userMapper::toResponse);
    }

    @Transactional
    public UserResponse updateUser(UUID id, UpdateUserRequest request, UUID updatedBy) {
        User user = findActiveUser(id);

        if (request.firstName()  != null) user.setFirstName(request.firstName());
        if (request.lastName()   != null) user.setLastName(request.lastName());
        if (request.phone()      != null) user.setPhone(request.phone());
        if (request.avatarUrl()  != null) user.setAvatarUrl(request.avatarUrl());

        user = userRepository.save(user);
        log.info("User updated: {} by {}", id, updatedBy);
        kinesisEventService.publishUserUpdated(user, updatedBy);

        return userMapper.toResponse(user);
    }

    @Transactional
    public void deleteUser(UUID id, UUID deletedBy) {
        User user = findActiveUser(id);
        user.setStatus(User.UserStatus.DELETED);
        userRepository.save(user);
        log.info("User soft-deleted: {} by {}", id, deletedBy);
        kinesisEventService.publishUserDeleted(id, deletedBy);
    }

    @Transactional
    public Set<RoleResponse> assignRole(UUID userId, String roleName, UUID assignedBy) {
        User user = findActiveUser(userId);
        Role role = roleRepository.findByName(roleName)
                .orElseThrow(() -> new UserException("Role not found: " + roleName, "ROLE_NOT_FOUND"));

        user.getRoles().add(role);
        userRepository.save(user);
        log.info("Role {} assigned to user {} by {}", roleName, userId, assignedBy);
        kinesisEventService.publishRoleAssigned(userId, roleName, assignedBy);

        return user.getRoles().stream()
                .map(userMapper::toRoleResponse)
                .collect(Collectors.toSet());
    }

    @Transactional
    public Set<RoleResponse> revokeRole(UUID userId, String roleName, UUID revokedBy) {
        User user = findActiveUser(userId);
        user.getRoles().removeIf(r -> r.getName().equals(roleName));
        userRepository.save(user);
        log.info("Role {} revoked from user {} by {}", roleName, userId, revokedBy);

        return user.getRoles().stream()
                .map(userMapper::toRoleResponse)
                .collect(Collectors.toSet());
    }

    @Transactional
    public void suspendUser(UUID userId, UUID suspendedBy) {
        User user = findActiveUser(userId);
        user.setStatus(User.UserStatus.SUSPENDED);
        userRepository.save(user);
        log.info("User suspended: {} by {}", userId, suspendedBy);
        kinesisEventService.publishUserSuspended(userId, suspendedBy);
    }

    @Transactional
    public void activateUser(UUID userId, UUID activatedBy) {
        User user = userRepository.findById(userId)
                .orElseThrow(() -> new UserException("User not found", "USER_NOT_FOUND"));
        user.setStatus(User.UserStatus.ACTIVE);
        userRepository.save(user);
        log.info("User activated: {} by {}", userId, activatedBy);
    }

    private User findActiveUser(UUID id) {
        // Try by user-service UUID first, then by auth_id for cross-service callers
        User user = userRepository.findById(id)
                .or(() -> userRepository.findByAuthId(id))
                .orElseThrow(() -> new UserException("User not found", "USER_NOT_FOUND"));
        if (user.getStatus() == User.UserStatus.DELETED) {
            throw new UserException("User not found", "USER_NOT_FOUND");
        }
        return user;
    }
}
