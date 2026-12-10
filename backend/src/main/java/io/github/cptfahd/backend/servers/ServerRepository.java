package io.github.cptfahd.backend.servers;

import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;

import java.util.List;
import java.util.Optional;
import java.util.UUID;

public interface ServerRepository extends JpaRepository<Server, UUID> {

    Optional<Server> findByInviteCode(String inviteCode);

    boolean existsByInviteCode(String inviteCode);

    /** The servers a user belongs to, in the order they joined them. */
    @Query("select m.server from Membership m where m.user.id = :userId order by m.createdAt")
    List<Server> findAllByMemberId(UUID userId);
}
