package io.github.cptfahd.backend.channels;

import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;

import java.util.List;
import java.util.UUID;

public interface ChannelRepository extends JpaRepository<Channel, UUID> {

    List<Channel> findAllByServerIdOrderByPositionAscCreatedAtAsc(UUID serverId);

    /** -1 when the server has no channels, so "max + 1" starts at 0. */
    @Query("select coalesce(max(c.position), -1) from Channel c where c.server.id = :serverId")
    int findMaxPosition(UUID serverId);
}
