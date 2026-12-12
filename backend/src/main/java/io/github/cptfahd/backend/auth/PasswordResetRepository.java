package io.github.cptfahd.backend.auth;

import jakarta.persistence.LockModeType;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Lock;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;

import java.time.OffsetDateTime;
import java.util.Optional;
import java.util.UUID;

public interface PasswordResetRepository extends JpaRepository<PasswordReset, UUID> {

    /** Locked, so one code can't be redeemed twice at once. */
    @Lock(LockModeType.PESSIMISTIC_WRITE)
    Optional<PasswordReset> findByCodeHash(String codeHash);

    @Modifying
    @Query("delete from PasswordReset r where r.user.id = :userId")
    void deleteByUserId(UUID userId);

    @Modifying
    @Query("delete from PasswordReset r where r.expiresAt < :before")
    int deleteExpiredBefore(OffsetDateTime before);
}
