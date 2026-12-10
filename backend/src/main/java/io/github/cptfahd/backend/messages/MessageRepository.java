package io.github.cptfahd.backend.messages;

import org.springframework.data.domain.Limit;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;

import java.time.OffsetDateTime;
import java.util.List;
import java.util.Optional;
import java.util.UUID;

public interface MessageRepository extends JpaRepository<Message, UUID> {

    /** The newest messages in a channel, newest first. Authors are fetched in the same query. */
    @Query("""
            select m from Message m join fetch m.author
            where m.channel.id = :channelId
            order by m.createdAt desc, m.id desc""")
    List<Message> findLatest(UUID channelId, Limit limit);

    /** The page of messages older than the cursor (createdAt, id), newest first. */
    @Query("""
            select m from Message m join fetch m.author
            where m.channel.id = :channelId
              and (m.createdAt < :createdAt or (m.createdAt = :createdAt and m.id < :id))
            order by m.createdAt desc, m.id desc""")
    List<Message> findBefore(UUID channelId, OffsetDateTime createdAt, UUID id, Limit limit);

    @Query("select m from Message m join fetch m.author join fetch m.channel where m.id = :id")
    Optional<Message> findWithAuthorAndChannel(UUID id);
}
