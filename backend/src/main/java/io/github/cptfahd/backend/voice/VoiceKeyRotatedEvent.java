package io.github.cptfahd.backend.voice;

import java.util.UUID;

/** A server's call key was replaced; relayed after commit as voice.key.rotated. Carries no key material. */
public record VoiceKeyRotatedEvent(UUID serverId) {
}
