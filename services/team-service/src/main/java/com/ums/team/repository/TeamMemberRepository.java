package com.ums.team.repository;

import com.ums.team.entity.TeamMember;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;
import org.springframework.stereotype.Repository;

import java.util.List;
import java.util.Optional;
import java.util.UUID;

@Repository
public interface TeamMemberRepository extends JpaRepository<TeamMember, UUID> {

    Optional<TeamMember> findByTeamIdAndUserId(UUID teamId, UUID userId);
    @Query("SELECT m FROM TeamMember m JOIN FETCH m.team WHERE m.team.id = :teamId")
    List<TeamMember> findByTeamId(@Param("teamId") UUID teamId);

    boolean existsByTeamIdAndUserId(UUID teamId, UUID userId);

    long countByTeamId(UUID teamId);

    void deleteByTeamIdAndUserId(UUID teamId, UUID userId);
}
