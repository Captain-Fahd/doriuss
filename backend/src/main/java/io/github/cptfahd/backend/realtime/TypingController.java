package io.github.cptfahd.backend.realtime;

import io.github.cptfahd.backend.auth.AuthUser;
import io.github.cptfahd.backend.channels.ChannelRepository;
import io.github.cptfahd.backend.channels.ChannelType;
import io.github.cptfahd.backend.servers.MembershipRepository;
import lombok.RequiredArgsConstructor;
import org.springframework.data.redis.core.StringRedisTemplate;
import org.springframework.messaging.handler.annotation.DestinationVariable;
import org.springframework.messaging.handler.annotation.MessageMapping;
import org.springframework.stereotype.Controller;

import java.security.Principal;
import java.time.Duration;
import java.util.Map;
import java.util.UUID;

/**
 * {@code SEND /app/channels/{id}/typing} (no body) while the user types. Others on the channel topic get a
 * {@code typing} event. Clients should send at most every few seconds and show the indicator for about
 * {@link #CLIENT_DISPLAY} after the last event; a sent message from that user also ends it.
 */
@Controller
@RequiredArgsConstructor
public class TypingController {

    /** At most one typing event per user and channel in this window, across all instances. */
    static final Duration THROTTLE = Duration.ofSeconds(3);
    static final Duration CLIENT_DISPLAY = Duration.ofSeconds(6);

    private final ChannelRepository channels;
    private final MembershipRepository memberships;
    private final StringRedisTemplate redis;
    private final RealtimeBroadcaster broadcaster;

    @MessageMapping("/channels/{channelId}/typing")
    public void typing(@DestinationVariable UUID channelId, Principal principal) {
        AuthUser user = StompUsers.user(principal).orElse(null);
        if (user == null) return;
        var channel = channels.findById(channelId).orElse(null);
        if (channel == null || channel.getType() != ChannelType.TEXT) return;
        UUID serverId = channels.findServerIdById(channelId).orElseThrow();
        if (!memberships.existsByServerIdAndUserId(serverId, user.id())) return;

        Boolean first = redis.opsForValue().setIfAbsent("typing:" + channelId + ":" + user.id(), "1", THROTTLE);
        if (Boolean.TRUE.equals(first)) {
            broadcaster.send(Topics.channel(channelId), "typing", Map.of(
                    "channelId", channelId,
                    "userId", user.id(),
                    "username", user.username(),
                    "displayName", user.displayName()));
        }
    }
}
