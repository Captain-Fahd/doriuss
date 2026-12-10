package io.github.cptfahd.backend.voice;

import io.github.cptfahd.backend.servers.MemberLeftEvent;
import lombok.RequiredArgsConstructor;
import org.springframework.context.ApplicationEventPublisher;
import org.springframework.context.event.EventListener;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Component;
import org.springframework.transaction.annotation.Transactional;

import java.security.SecureRandom;
import java.time.OffsetDateTime;
import java.util.Base64;
import java.util.UUID;

/**
 * The end-to-end encryption key for a server's calls. Clients get it only through member-checked
 * requests and never send it anywhere; LiveKit never sees it.
 * <p>
 * Trust: whoever runs the backend (and its database) can read these keys. That protects calls from
 * the media provider, not from the server's own operator; see CONTEXT.md.
 */
@Component
@RequiredArgsConstructor
public class VoiceKeys {

    /** LiveKit clients keep a ring of 16 keys, addressed by index; frames name the index they used. */
    static final int KEY_RING_SIZE = 16;

    private static final SecureRandom RANDOM = new SecureRandom();

    private final JdbcClient jdbc;
    private final ApplicationEventPublisher events;

    /** @param keyIndex where the key sits in the clients' key ring; it changes with every rotation */
    public record VoiceKey(String key, int keyIndex) {
    }

    /** The server's current key, created on first use. The caller has already checked membership. */
    @Transactional
    public VoiceKey current(UUID serverId) {
        jdbc.sql("""
                        INSERT INTO voice_keys (server_id, generation, secret, rotated_at)
                        VALUES (:server, 0, :secret, :now)
                        ON CONFLICT (server_id) DO NOTHING""")
                .param("server", serverId)
                .param("secret", newSecret())
                .param("now", OffsetDateTime.now())
                .update();
        return jdbc.sql("SELECT generation, secret FROM voice_keys WHERE server_id = :server")
                .param("server", serverId)
                .query((rs, n) -> toKey(rs.getInt("generation"), rs.getString("secret")))
                .single();
    }

    /** Someone left: replace the key, in the same transaction, so they can't decrypt later calls. */
    @EventListener
    public void onMemberLeft(MemberLeftEvent event) {
        int rotated = jdbc.sql("""
                        UPDATE voice_keys SET generation = generation + 1, secret = :secret, rotated_at = :now
                        WHERE server_id = :server""")
                .param("server", event.serverId())
                .param("secret", newSecret())
                .param("now", OffsetDateTime.now())
                .update();
        // No row means nobody has called yet; the first key will be made after they left.
        if (rotated > 0) events.publishEvent(new VoiceKeyRotatedEvent(event.serverId()));
    }

    private static VoiceKey toKey(int generation, String secret) {
        return new VoiceKey(secret, Math.floorMod(generation, KEY_RING_SIZE));
    }

    /** 256 random bits. */
    private static String newSecret() {
        byte[] bytes = new byte[32];
        RANDOM.nextBytes(bytes);
        return Base64.getUrlEncoder().withoutPadding().encodeToString(bytes);
    }
}
