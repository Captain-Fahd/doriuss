package io.github.cptfahd.backend.servers;

import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;

import java.util.List;
import java.util.Optional;
import java.util.UUID;

public interface MembershipRepository extends JpaRepository<Membership, UUID> {

    Optional<Membership> findByServerIdAndUserId(UUID serverId, UUID userId);

    boolean existsByServerIdAndUserId(UUID serverId, UUID userId);

    @Query("select m.server.id from Membership m where m.user.id = :userId")
    List<UUID> findServerIdsByUserId(UUID userId);

    /** Fetches the users in the same query, so listing members isn't N+1. */
    @Query("select m from Membership m join fetch m.user where m.server.id = :serverId order by m.createdAt")
    List<Membership> findAllWithUserByServerId(UUID serverId);
}
