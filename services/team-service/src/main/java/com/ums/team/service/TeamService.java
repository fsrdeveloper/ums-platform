package com.ums.team.service;

import com.ums.team.dto.request.AddMemberRequest;
import com.ums.team.dto.request.CreateTeamRequest;
import com.ums.team.dto.response.TeamMemberResponse;
import com.ums.team.dto.response.TeamResponse;
import com.ums.team.entity.Team;
import com.ums.team.entity.TeamMember;
import com.ums.team.exception.TeamException;
import com.ums.team.mapper.TeamMapper;
import com.ums.team.repository.TeamMemberRepository;
import com.ums.team.repository.TeamRepository;
import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.Pageable;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.util.List;
import java.util.UUID;

@Slf4j
@Service
@RequiredArgsConstructor
public class TeamService {

    private final TeamRepository       teamRepository;
    private final TeamMemberRepository memberRepository;
    private final TeamMapper           teamMapper;
    private final KinesisEventService  kinesisEventService;

    @Transactional
    public TeamResponse createTeam(CreateTeamRequest request, UUID creatorId) {
        Team team = Team.builder()
                .name(request.name())
                .description(request.description())
                .ownerId(creatorId)
                .maxMembers(request.maxMembers() != null ? request.maxMembers() : 100)
                .build();

        TeamMember ownerMember = TeamMember.builder()
                .team(team)
                .userId(creatorId)
                .role(TeamMember.MemberRole.ADMIN)
                .invitedBy(creatorId)
                .build();
        team.getMembers().add(ownerMember);

        team = teamRepository.save(team);
        log.info("Team created: {} by {}", team.getId(), creatorId);
        kinesisEventService.publishTeamCreated(team, creatorId);
        return teamMapper.toResponse(team);
    }

    @Transactional(readOnly = true)
    public TeamResponse getTeam(UUID id) {
        return teamMapper.toResponse(findActive(id));
    }

    @Transactional(readOnly = true)
    public Page<TeamResponse> listTeams(Pageable pageable) {
        return teamRepository.findAllByStatus(Team.TeamStatus.ACTIVE, pageable)
                .map(teamMapper::toResponse);
    }

    @Transactional(readOnly = true)
    public Page<TeamResponse> listMyTeams(UUID userId, Pageable pageable) {
        return teamRepository.findByMemberUserId(userId, pageable)
                .map(teamMapper::toResponse);
    }

    @Transactional
    public List<TeamMemberResponse> getMembers(UUID teamId) {
        findActive(teamId);
        return memberRepository.findByTeamId(teamId).stream()
                .map(teamMapper::toMemberResponse)
                .collect(java.util.stream.Collectors.toList());
    }

    @Transactional
    public TeamMemberResponse addMember(UUID teamId, AddMemberRequest request, UUID addedBy) {
        Team team = findActive(teamId);

        if (memberRepository.existsByTeamIdAndUserId(teamId, request.userId())) {
            throw new TeamException("User already a member", "ALREADY_MEMBER");
        }

        if (memberRepository.countByTeamId(teamId) >= team.getMaxMembers()) {
            throw new TeamException("Team is full", "TEAM_FULL");
        }

        TeamMember.MemberRole role = TeamMember.MemberRole.MEMBER;
        if (request.role() != null) {
            try {
                role = TeamMember.MemberRole.valueOf(request.role().toUpperCase());
            } catch (IllegalArgumentException e) {
                throw new TeamException("Invalid role: " + request.role(), "INVALID_ROLE");
            }
        }

        TeamMember member = memberRepository.save(TeamMember.builder()
                .team(team)
                .userId(request.userId())
                .role(role)
                .invitedBy(addedBy)
                .build());

        kinesisEventService.publishMemberAdded(teamId, request.userId(), role.name(), addedBy);
        return teamMapper.toMemberResponse(member);
    }

    @Transactional
    public void removeMember(UUID teamId, UUID userId, UUID removedBy) {
        findActive(teamId);
        if (!memberRepository.existsByTeamIdAndUserId(teamId, userId)) {
            throw new TeamException("User is not a member", "NOT_A_MEMBER");
        }
        memberRepository.deleteByTeamIdAndUserId(teamId, userId);
        kinesisEventService.publishMemberRemoved(teamId, userId, removedBy);
    }

    @Transactional
    public void archiveTeam(UUID teamId, UUID archivedBy) {
        Team team = findActive(teamId);
        team.setStatus(Team.TeamStatus.ARCHIVED);
        teamRepository.save(team);
        log.info("Team archived: {} by {}", teamId, archivedBy);
    }

    private Team findActive(UUID id) {
        Team team = teamRepository.findById(id)
                .orElseThrow(() -> new TeamException("Team not found", "TEAM_NOT_FOUND"));
        if (team.getStatus() == Team.TeamStatus.ARCHIVED) {
            throw new TeamException("Team not found", "TEAM_NOT_FOUND");
        }
        return team;
    }
}
