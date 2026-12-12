package io.github.cptfahd.backend.voice;

import io.github.cptfahd.backend.auth.AuthUser;
import io.github.cptfahd.backend.channels.Channel;
import io.github.cptfahd.backend.channels.ChannelRepository;
import io.github.cptfahd.backend.channels.ChannelType;
import io.github.cptfahd.backend.common.ApiException;
import io.github.cptfahd.backend.realtime.RealtimeBroadcaster;
import io.github.cptfahd.backend.realtime.Topics;
import io.github.cptfahd.backend.channels.ChannelDeletedEvent;
import io.github.cptfahd.backend.servers.MemberLeftEvent;
import io.github.cptfahd.backend.servers.ServerAccess;
import lombok.RequiredArgsConstructor;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.scheduling.annotation.Async;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.transaction.event.TransactionalEventListener;

import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.UUID;

/**
 * Voice channels. Each one is a LiveKit room named by the channel's id. The backend hands out join
 * tokens to members, and learns who joined or left from LiveKit's webhooks, which it relays to the
 * server's subscribers as {@code voice.changed}.
 */
@Service
@RequiredArgsConstructor
public class VoiceService {

    private static final Logger log = LoggerFactory.getLogger(VoiceService.class);

    private final ChannelRepository channels;
    private final ServerAccess access;
    private final LiveKitProperties properties;
    private final LiveKitTokens tokens;
    private final VoiceRoster roster;
    private final RealtimeBroadcaster broadcaster;
    private final VoiceKeys keys;
    private final LiveKitRooms rooms;

    /** @param e2ee the server's call key; clients must encrypt with it, and join no call without it */
    public record JoinResponse(String url, String token, String room, VoiceKeys.VoiceKey e2ee) {
    }

    @Transactional
    public JoinResponse join(UUID channelId, AuthUser user) {
        Channel channel = channels.findById(channelId).orElseThrow(() -> ApiException.notFound("channel"));
        access.requireMember(channel.getServer().getId(), user.id(), "channel");
        if (channel.getType() != ChannelType.VOICE) {
            throw ApiException.badRequest("channel", "only voice channels can be joined");
        }
        String room = channelId.toString();
        String token = tokens.joinToken(user.id(), user.displayName(), room);
        return new JoinResponse(properties.url(), token, room, keys.current(channel.getServer().getId()));
    }

    /** The server's current call key, for members already in a call after a rotation. */
    @Transactional
    public VoiceKeys.VoiceKey key(UUID serverId, UUID userId) {
        access.requireMember(serverId, userId, "server");
        return keys.current(serverId);
    }

    /** After the rotation commits: members in a call fetch the new key. The event carries none. */
    @TransactionalEventListener
    public void onKeyRotated(VoiceKeyRotatedEvent event) {
        broadcaster.send(Topics.server(event.serverId()), "voice.key.rotated", Map.of("serverId", event.serverId()));
    }

    /**
     * Someone left or was removed: take them out of any of the server's calls they're in, on every device.
     * Their roster entry goes when LiveKit's participant_left webhook arrives.
     */
    @Async
    @TransactionalEventListener
    public void onMemberLeft(MemberLeftEvent event) {
        for (Channel channel : channels.findAllByServerIdOrderByPositionAscCreatedAtAsc(event.serverId())) {
            if (channel.getType() == ChannelType.VOICE && roster.participants(channel.getId()).contains(event.userId())) {
                rooms.removeParticipant(channel.getId().toString(), event.userId().toString());
            }
        }
    }

    /** A deleted voice channel's call ends for everyone in it. */
    @Async
    @TransactionalEventListener
    public void onChannelDeleted(ChannelDeletedEvent event) {
        if (event.type() != ChannelType.VOICE) return;
        if (!roster.participants(event.channelId()).isEmpty()) rooms.deleteRoom(event.channelId().toString());
        roster.clear(event.channelId());
    }

    /** Non-empty voice channels in the server, each with who is in it. */
    @Transactional(readOnly = true)
    public Map<UUID, List<UUID>> roster(UUID serverId, UUID userId) {
        access.requireMember(serverId, userId, "server");
        Map<UUID, List<UUID>> result = new LinkedHashMap<>();
        for (Channel channel : channels.findAllByServerIdOrderByPositionAscCreatedAtAsc(serverId)) {
            if (channel.getType() != ChannelType.VOICE) continue;
            List<UUID> inside = roster.participants(channel.getId());
            if (!inside.isEmpty()) result.put(channel.getId(), inside);
        }
        return result;
    }

    void participantJoined(String room, String identity, String sid) {
        withIds(room, identity).ifPresent(ids -> {
            if (roster.joined(ids.channel(), ids.user(), sid)) changed(ids.channel());
        });
    }

    void participantLeft(String room, String identity, String sid) {
        withIds(room, identity).ifPresent(ids -> {
            if (roster.left(ids.channel(), ids.user(), sid)) changed(ids.channel());
        });
    }

    void roomFinished(String room) {
        parse(room).ifPresent(channelId -> {
            if (roster.clear(channelId)) changed(channelId);
        });
    }

    private void changed(UUID channelId) {
        Optional<UUID> serverId = channels.findServerIdById(channelId);
        if (serverId.isEmpty()) {
            roster.clear(channelId); // the channel was deleted while people were in it
            return;
        }
        Map<String, Object> data = new LinkedHashMap<>();
        data.put("serverId", serverId.get());
        data.put("channelId", channelId);
        data.put("participants", roster.participants(channelId));
        broadcaster.send(Topics.server(serverId.get()), "voice.changed", data);
    }

    private record Ids(UUID channel, UUID user) {
    }

    private static Optional<Ids> withIds(String room, String identity) {
        Optional<UUID> channel = parse(room);
        Optional<UUID> user = parse(identity);
        if (channel.isEmpty() || user.isEmpty()) return Optional.empty();
        return Optional.of(new Ids(channel.get(), user.get()));
    }

    private static Optional<UUID> parse(String value) {
        try {
            return Optional.of(UUID.fromString(value));
        } catch (IllegalArgumentException | NullPointerException e) {
            log.debug("Ignoring LiveKit room or identity that isn't ours: {}", value);
            return Optional.empty();
        }
    }
}
