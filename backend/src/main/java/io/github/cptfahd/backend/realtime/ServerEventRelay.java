package io.github.cptfahd.backend.realtime;

import io.github.cptfahd.backend.servers.MemberRemovedEvent;
import io.github.cptfahd.backend.servers.ServerChangedEvent;
import lombok.RequiredArgsConstructor;
import org.springframework.stereotype.Component;
import org.springframework.transaction.event.TransactionalEventListener;

import java.util.Map;

/**
 * Tells a server's subscribers, after commit, that its details, channels or members changed; and a
 * removed member, on their own topic, that they were removed.
 */
@Component
@RequiredArgsConstructor
public class ServerEventRelay {

    private final RealtimeBroadcaster broadcaster;

    @TransactionalEventListener
    public void on(ServerChangedEvent event) {
        String type = switch (event.kind()) {
            case SERVER_UPDATED -> "server.updated";
            case SERVER_DELETED -> "server.deleted";
            case CHANNELS -> "channels.changed";
            case MEMBERS -> "members.changed";
        };
        broadcaster.send(Topics.server(event.serverId()), type, Map.of("serverId", event.serverId()));
    }

    /** Tells the removed user on their own topic, since they no longer hear the server's. */
    @TransactionalEventListener
    public void on(MemberRemovedEvent event) {
        broadcaster.send(Topics.user(event.userId()), "server.removed", Map.of("serverId", event.serverId()));
    }
}
