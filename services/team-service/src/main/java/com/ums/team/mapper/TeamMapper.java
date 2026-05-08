package com.ums.team.mapper;

import com.ums.team.dto.response.TeamMemberResponse;
import com.ums.team.dto.response.TeamResponse;
import com.ums.team.entity.Team;
import com.ums.team.entity.TeamMember;
import org.mapstruct.Mapper;
import org.mapstruct.Mapping;

@Mapper(componentModel = "spring")
public interface TeamMapper {

    @Mapping(target = "status",      expression = "java(team.getStatus().name())")
    @Mapping(target = "memberCount", expression = "java(team.getMembers().size())")
    TeamResponse toResponse(Team team);

    @Mapping(target = "role", expression = "java(member.getRole().name())")
    @Mapping(target = "id",   source = "id")
    @Mapping(target = "userId",   source = "userId")
    @Mapping(target = "joinedAt", source = "joinedAt")
    TeamMemberResponse toMemberResponse(TeamMember member);
}
