package io.github.cptfahd.backend.realtime;

import java.util.Optional;
import java.util.UUID;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/**
 * The STOMP destinations clients subscribe to. Every event on them is JSON: {@code {"type": ..., "data": ...}}.
 * <ul>
 *   <li>{@code /topic/channels/{id}}: message.created, message.updated, message.deleted, typing</li>
 *   <li>{@code /topic/servers/{id}}: presence, channels.changed, members.changed, server.updated, server.deleted,
 *       voice.changed, voice.key.rotated</li>
 *   <li>{@code /topic/users/{id}}: events for one user only, e.g. server.removed. Only that user may subscribe.</li>
 * </ul>
 */
public final class Topics {

    private static final Pattern CHANNEL = Pattern.compile("^/topic/channels/([0-9a-fA-F-]{36})$");
    private static final Pattern SERVER = Pattern.compile("^/topic/servers/([0-9a-fA-F-]{36})$");
    private static final Pattern USER = Pattern.compile("^/topic/users/([0-9a-fA-F-]{36})$");

    private Topics() {
    }

    public static String channel(UUID channelId) {
        return "/topic/channels/" + channelId;
    }

    public static String server(UUID serverId) {
        return "/topic/servers/" + serverId;
    }

    public static String user(UUID userId) {
        return "/topic/users/" + userId;
    }

    static Optional<UUID> userId(String destination) {
        return match(USER, destination);
    }

    static Optional<UUID> channelId(String destination) {
        return match(CHANNEL, destination);
    }

    static Optional<UUID> serverId(String destination) {
        return match(SERVER, destination);
    }

    private static Optional<UUID> match(Pattern pattern, String destination) {
        if (destination == null) return Optional.empty();
        Matcher m = pattern.matcher(destination);
        if (!m.matches()) return Optional.empty();
        try {
            return Optional.of(UUID.fromString(m.group(1)));
        } catch (IllegalArgumentException e) {
            return Optional.empty();
        }
    }
}
