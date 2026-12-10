package io.github.cptfahd.backend.messages;

import io.github.cptfahd.backend.auth.User;
import io.github.cptfahd.backend.channels.Channel;
import jakarta.persistence.*;
import lombok.*;

import java.time.OffsetDateTime;
import java.time.temporal.ChronoUnit;
import java.util.UUID;

@Entity
@Table(name = "messages")
@Getter
@Setter
@NoArgsConstructor
@AllArgsConstructor
@Builder
public class Message {

    @Id
    @GeneratedValue(strategy = GenerationType.UUID)
    private UUID id;

    @ManyToOne(fetch = FetchType.LAZY, optional = false)
    @JoinColumn(name = "channel_id", nullable = false)
    private Channel channel;

    @ManyToOne(fetch = FetchType.LAZY, optional = false)
    @JoinColumn(name = "author_id", nullable = false)
    private User author;

    @Column(name = "content", nullable = false, length = 4000)
    private String content;

    @Column(name = "created_at", nullable = false, updatable = false)
    private OffsetDateTime createdAt;

    @Column(name = "updated_at", nullable = false)
    private OffsetDateTime updatedAt;

    /** Set when the author changes the content; null for a message never edited. */
    @Column(name = "edited_at")
    private OffsetDateTime editedAt;

    @PrePersist
    private void onCreate() {
        // Postgres keeps microseconds. Truncating here means the value in the create response is the
        // same one a later history fetch returns, so clients can compare and page by it.
        this.createdAt = OffsetDateTime.now().truncatedTo(ChronoUnit.MICROS);
        this.updatedAt = createdAt;
    }

    @PreUpdate
    private void onUpdate() {
        this.updatedAt = OffsetDateTime.now().truncatedTo(ChronoUnit.MICROS);
    }
}
