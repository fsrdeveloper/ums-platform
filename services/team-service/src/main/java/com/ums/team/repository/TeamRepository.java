package com.ums.team.repository;

import com.ums.team.entity.Team;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;
import org.springframework.stereotype.Repository;

import java.util.UUID;

@Repository
public interface TeamRepository extends JpaRepository<Team, UUID> {

    Page<Team> findAllByStatus(Team.TeamStatus status, Pageable pageable);

    @Query("SELECT t FROM Team t JOIN t.members m WHERE m.userId = :userId AND t.status = 'ACTIVE'")
    Page<Team> findByMemberUserId(UUID userId, Pageable pageable);
}
