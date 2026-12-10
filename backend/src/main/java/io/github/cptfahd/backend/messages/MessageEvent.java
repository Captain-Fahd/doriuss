package io.github.cptfahd.backend.messages;

import io.github.cptfahd.backend.messages.dto.MessageResponse;

import java.util.UUID;

/**
 * Published inside the transaction that changed a message. Listeners that broadcast it should run
 * after commit, so nobody hears about a message that was rolled back.
 *
 * @param message the message as saved; for {@link Kind#DELETED} it is the last state before deletion
 */
public record MessageEvent(Kind kind, UUID channelId, MessageResponse message) {
    public enum Kind { CREATED, UPDATED, DELETED }
}
