package io.github.cptfahd.backend.messages.dto;

import io.github.cptfahd.backend.auth.User;
import io.github.cptfahd.backend.messages.Message;

import java.time.OffsetDateTime;
import java.util.UUID;

public record MessageResponse(UUID id, UUID channelId, Author author, String content,
                              OffsetDateTime createdAt, OffsetDateTime editedAt) {

    /** The author as other members see them: no email. */
    public record Author(UUID id, String username, String displayName) {
        static Author from(User user) {
            return new Author(user.getId(), user.getUsername(), user.getDisplayName());
        }
    }

    public static MessageResponse from(Message message) {
        return new MessageResponse(message.getId(), message.getChannel().getId(), Author.from(message.getAuthor()),
                message.getContent(), message.getCreatedAt(), message.getEditedAt());
    }
}
