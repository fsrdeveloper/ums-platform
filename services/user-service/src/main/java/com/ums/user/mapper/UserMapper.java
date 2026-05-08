package com.ums.user.mapper;

import com.ums.user.dto.response.RoleResponse;
import com.ums.user.dto.response.UserResponse;
import com.ums.user.entity.Role;
import com.ums.user.entity.User;
import org.mapstruct.Mapper;
import org.mapstruct.Mapping;

@Mapper(componentModel = "spring")
public interface UserMapper {

    @Mapping(target = "fullName", expression = "java(user.getFullName())")
    @Mapping(target = "status",   expression = "java(user.getStatus().name())")
    UserResponse toResponse(User user);

    RoleResponse toRoleResponse(Role role);
}
