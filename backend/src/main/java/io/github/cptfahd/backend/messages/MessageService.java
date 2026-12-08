package io.github.cptfahd.backend.messages;

import io.github.cptfahd.backend.auth.UserRepository;
import io.github.cptfahd.backend.channels.Channel;
import io.github.cptfahd.backend.channels.ChannelRepository;
import io.github.cptfahd.backend.channels.ChannelType;
import io.github.cptfahd.backend.common.ApiException;
import io.github.cptfahd.backend.messages.dto.MessageRequest;
import io.github.cptfahd.backend.messages.dto.MessageResponse;
import io.github.cptfahd.backend.servers.Membership;
import io.github.cptfahd.backend.servers.ServerAccess;
import lombok.RequiredArgsConstructor;
import org.springframework.context.ApplicationEventPublisher;
import org.springframework.data.domain.Limit;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.OffsetDateTime;
import java.time.temporal.ChronoUnit;
import java.util.ArrayList;
import java.util.Collections;
import java.util.List;
import java.util.UUID;

@Service
@RequiredArgsConstructor
@Transactional
public class MessageService {

    public static final int DEFAULT_PAGE_SIZE = 50;
    public static final int MAX_PAGE_SIZE = 100;

    private final MessageRepository messages;
    private final ChannelRepository channels;
    private final UserRepository users;
    private final ServerAccess access;
    private final ApplicationEventPublisher events;

    /**
     * A page of history in chronological order (oldest first): the newest {@code limit} messages,
     * or, with {@code before}, the {@code limit} messages just older than that one.
     */
    @Transactional(readOnly = true)
    public List<MessageResponse> history(UUID channelId, UUID userId, UUID before, Integer limit) {
        Channel channel = requireTextChannelMember(channelId, userId);
        Limit pageSize = Limit.of(clamp(limit));

        List<Message> page;
        if (before == null) {
            page = messages.findLatest(channel.getId(), pageSize);
        } else {
            Message cursor = messages.findById(before)
                    .filter(m -> m.getChannel().getId().equals(channelId))
                    .orElseThrow(() -> ApiException.badRequest("before", "is not a message in this channel"));
            page = messages.findBefore(channel.getId(), cursor.getCreatedAt(), cursor.getId(), pageSize);
        }

        List<MessageResponse> result = new ArrayList<>(page.stream().map(MessageResponse::from).toList());
        Collections.reverse(result);
        return result;
    }

    public MessageResponse send(UUID channelId, UUID userId, MessageRequest request) {
        Channel channel = requireTextChannelMember(channelId, userId);
        Message message = messages.save(Message.builder()
                .channel(channel)
                .author(users.getReferenceById(userId))
                .content(request.content().strip())
                .build());
        MessageResponse response = MessageResponse.from(message);
        events.publishEvent(new MessageEvent(MessageEvent.Kind.CREATED, channelId, response));
        return response;
    }

    /** Only the author can edit, and only while still a member of the server. */
    public MessageResponse edit(UUID messageId, UUID userId, MessageRequest request) {
        Message message = findForMember(messageId, userId);
        if (!message.getAuthor().getId().equals(userId)) {
            throw ApiException.forbidden("only the author can edit a message");
        }
        String content = request.content().strip();
        if (!content.equals(message.getContent())) {
            message.setContent(content);
            message.setEditedAt(OffsetDateTime.now().truncatedTo(ChronoUnit.MICROS));
        }
        MessageResponse response = MessageResponse.from(message);
        events.publishEvent(new MessageEvent(MessageEvent.Kind.UPDATED, response.channelId(), response));
        return response;
    }

    /** The author, or the server's owner or an admin, can delete. */
    public void delete(UUID messageId, UUID userId) {
        Message message = messages.findWithAuthorAndChannel(messageId)
                .orElseThrow(() -> ApiException.notFound("message"));
        Membership membership = access.requireMember(message.getChannel().getServer().getId(), userId, "message");
        boolean isAuthor = message.getAuthor().getId().equals(userId);
        if (!isAuthor && !membership.getRole().canManageServer()) {
            throw ApiException.forbidden("only the author, the owner or an admin can delete a message");
        }
        MessageResponse response = MessageResponse.from(message);
        messages.delete(message);
        events.publishEvent(new MessageEvent(MessageEvent.Kind.DELETED, response.channelId(), response));
    }

    private Message findForMember(UUID messageId, UUID userId) {
        Message message = messages.findWithAuthorAndChannel(messageId)
                .orElseThrow(() -> ApiException.notFound("message"));
        access.requireMember(message.getChannel().getServer().getId(), userId, "message");
        return message;
    }

    private Channel requireTextChannelMember(UUID channelId, UUID userId) {
        Channel channel = channels.findById(channelId).orElseThrow(() -> ApiException.notFound("channel"));
        access.requireMember(channel.getServer().getId(), userId, "channel");
        if (channel.getType() != ChannelType.TEXT) {
            throw ApiException.badRequest("channel", "only text channels have messages");
        }
        return channel;
    }

    private static int clamp(Integer limit) {
        if (limit == null) return DEFAULT_PAGE_SIZE;
        return Math.max(1, Math.min(limit, MAX_PAGE_SIZE));
    }
}
