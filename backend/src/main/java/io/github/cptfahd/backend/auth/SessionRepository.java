package io.github.cptfahd.backend.auth;

import jakarta.persistence.LockModeType;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Lock;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;

import java.time.OffsetDateTime;
import java.util.List;
import java.util.Optional;
import java.util.UUID;

public interface SessionRepository extends JpaRepository<AuthSession, UUID> {

    /** Locked, so two refreshes with the same token can't both rotate it. */
    @Lock(LockModeType.PESSIMISTIC_WRITE)
    Optional<AuthSession> findByRefreshHash(String refreshHash);

    Optional<AuthSession> findByPreviousHash(String previousHash);

    /** The user behind an access token, if its session is still active. Checked on every request. */
    @Query("""
            select s.user from AuthSession s
            where s.id = :sessionId and s.user.id = :userId and s.revokedAt is null and s.expiresAt > :now""")
    Optional<User> findActiveUser(UUID sessionId, UUID userId, OffsetDateTime now);

    @Query("""
            select s from AuthSession s
            where s.user.id = :userId and s.revokedAt is null and s.expiresAt > :now
            order by s.lastUsedAt desc""")
    List<AuthSession> findActiveByUserId(UUID userId, OffsetDateTime now);

    /** Expired or revoked before {@code before}: nothing can use them any more. */
    @Modifying
    @Query("delete from AuthSession s where s.expiresAt < :before or s.revokedAt < :before")
    int deleteDeadBefore(OffsetDateTime before);
}
