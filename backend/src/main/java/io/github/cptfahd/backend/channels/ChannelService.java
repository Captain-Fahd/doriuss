package io.github.cptfahd.backend.channels;

import io.github.cptfahd.backend.channels.dto.ChannelResponse;
import io.github.cptfahd.backend.channels.dto.CreateChannelRequest;
import io.github.cptfahd.backend.channels.dto.RenameChannelRequest;
import io.github.cptfahd.backend.common.ApiException;
import io.github.cptfahd.backend.servers.ServerAccess;
import io.github.cptfahd.backend.servers.ServerCreatedEvent;
import io.github.cptfahd.backend.servers.ServerRepository;
import io.github.cptfahd.backend.servers.ServerChangedEvent;
import lombok.RequiredArgsConstructor;
import org.springframework.context.ApplicationEventPublisher;
import org.springframework.context.event.EventListener;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.util.List;
import java.util.Locale;
import java.util.UUID;

@Service
@RequiredArgsConstructor
@Transactional
public class ChannelService {

    private final ChannelRepository channels;
    private final ServerRepository servers;
    private final ServerAccess access;
    private final ApplicationEventPublisher events;

    /** Every new server starts with one text and one voice channel. */
    @EventListener
    public void onServerCreated(ServerCreatedEvent event) {
        var server = servers.getReferenceById(event.serverId());
        channels.save(Channel.builder().server(server).name("general").type(ChannelType.TEXT).position(0).build());
        channels.save(Channel.builder().server(server).name("General").type(ChannelType.VOICE).position(1).build());
    }

    @Transactional(readOnly = true)
    public List<ChannelResponse> list(UUID serverId, UUID userId) {
        access.requireMember(serverId, userId, "server");
        return channels.findAllByServerIdOrderByPositionAscCreatedAtAsc(serverId).stream()
                .map(ChannelResponse::from)
                .toList();
    }

    /** Appends the channel at the end of the server's list. */
    public ChannelResponse create(UUID serverId, UUID userId, CreateChannelRequest request) {
        var server = access.requireManager(serverId, userId, "server").getServer();
        Channel channel = channels.save(Channel.builder()
                .server(server)
                .name(normalizeName(request.name(), request.type()))
                .type(request.type())
                .position(channels.findMaxPosition(serverId) + 1)
                .build());
        channelsChanged(serverId);
        return ChannelResponse.from(channel);
    }

    public ChannelResponse rename(UUID channelId, UUID userId, RenameChannelRequest request) {
        Channel channel = findForManager(channelId, userId);
        channel.setName(normalizeName(request.name(), channel.getType()));
        channelsChanged(channel.getServer().getId());
        return ChannelResponse.from(channel);
    }

    public void delete(UUID channelId, UUID userId) {
        Channel channel = findForManager(channelId, userId);
        channels.delete(channel);
        events.publishEvent(new ChannelDeletedEvent(channel.getServer().getId(), channelId, channel.getType()));
        channelsChanged(channel.getServer().getId());
    }

    private void channelsChanged(UUID serverId) {
        events.publishEvent(new ServerChangedEvent(serverId, ServerChangedEvent.Kind.CHANNELS));
    }

    private Channel findForManager(UUID channelId, UUID userId) {
        Channel channel = channels.findById(channelId).orElseThrow(() -> ApiException.notFound("channel"));
        access.requireManager(channel.getServer().getId(), userId, "channel");
        return channel;
    }

    /**
     * Text channels are referred to as #name, so they get Discord's slug style ("Off Topic" → "off-topic").
     * Voice channel names are shown as typed.
     */
    static String normalizeName(String name, ChannelType type) {
        String trimmed = name.trim();
        if (type == ChannelType.VOICE) {
            return trimmed;
        }
        return trimmed.toLowerCase(Locale.ROOT).replaceAll("\\s+", "-");
    }
}
