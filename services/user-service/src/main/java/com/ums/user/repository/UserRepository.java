package com.ums.user.repository;

import com.ums.user.entity.User;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;
import org.springframework.stereotype.Repository;

import java.util.Optional;
import java.util.UUID;

@Repository
public interface UserRepository extends JpaRepository<User, UUID> {

    Optional<User> findByAuthId(UUID authId);

    boolean existsByAuthId(UUID authId);

    @Query("SELECT u FROM User u WHERE LOWER(u.email) = LOWER(:email) AND u.status != 'DELETED'")
    Optional<User> findActiveByEmail(String email);

    boolean existsByEmailIgnoreCase(String email);

    @Query("SELECT u FROM User u WHERE u.status != 'DELETED'")
    Page<User> findAllActive(Pageable pageable);

    @Query("SELECT u FROM User u WHERE u.status != 'DELETED' AND " +
           "(LOWER(u.firstName) LIKE LOWER(CONCAT('%',:query,'%')) OR " +
           " LOWER(u.lastName)  LIKE LOWER(CONCAT('%',:query,'%')) OR " +
           " LOWER(u.email)     LIKE LOWER(CONCAT('%',:query,'%')))")
    Page<User> search(String query, Pageable pageable);
}
