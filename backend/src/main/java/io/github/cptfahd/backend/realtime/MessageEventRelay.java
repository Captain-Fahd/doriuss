package io.github.cptfahd.backend.realtime;

import io.github.cptfahd.backend.messages.MessageEvent;
import lombok.RequiredArgsConstructor;
import org.springframework.stereotype.Component;
import org.springframework.transaction.event.TransactionalEventListener;

import java.util.Map;

/** Broadcasts message changes to the channel's topic once they are committed. */
@Component
@RequiredArgsConstructor
public class MessageEventRelay {

    private final RealtimeBroadcaster broadcaster;

    @TransactionalEventListener
    public void on(MessageEvent event) {
        String destination = Topics.channel(event.channelId());
        switch (event.kind()) {
            case CREATED -> broadcaster.send(destination, "message.created", event.message());
            case UPDATED -> broadcaster.send(destination, "message.updated", event.message());
            case DELETED -> broadcaster.send(destination, "message.deleted",
                    Map.of("id", event.message().id(), "channelId", event.channelId()));
        }
    }
}
