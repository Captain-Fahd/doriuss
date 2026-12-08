package io.github.cptfahd.backend.messages;

import io.github.cptfahd.backend.auth.AuthUser;
import io.github.cptfahd.backend.messages.dto.MessageRequest;
import io.github.cptfahd.backend.messages.dto.MessageResponse;
import jakarta.validation.Valid;
import lombok.RequiredArgsConstructor;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.*;

import java.util.List;
import java.util.UUID;

/**
 * Message history and writes. Sending goes over REST rather than the WebSocket so the sender gets a
 * normal response (or a field error) back; everyone, the sender included, then hears about it as a
 * live event on the channel's topic.
 */
@RestController
@RequestMapping("/api/v1")
@RequiredArgsConstructor
public class MessageController {

    private final MessageService messageService;

    /** Oldest first. Pass the oldest id you have as {@code before} to page back. */
    @GetMapping("/channels/{channelId}/messages")
    public List<MessageResponse> history(@AuthenticationPrincipal AuthUser user, @PathVariable UUID channelId,
                                         @RequestParam(required = false) UUID before,
                                         @RequestParam(required = false) Integer limit) {
        return messageService.history(channelId, user.id(), before, limit);
    }

    @PostMapping("/channels/{channelId}/messages")
    @ResponseStatus(HttpStatus.CREATED)
    public MessageResponse send(@AuthenticationPrincipal AuthUser user, @PathVariable UUID channelId,
                                @Valid @RequestBody MessageRequest request) {
        return messageService.send(channelId, user.id(), request);
    }

    @PatchMapping("/messages/{messageId}")
    public MessageResponse edit(@AuthenticationPrincipal AuthUser user, @PathVariable UUID messageId,
                                @Valid @RequestBody MessageRequest request) {
        return messageService.edit(messageId, user.id(), request);
    }

    @DeleteMapping("/messages/{messageId}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void delete(@AuthenticationPrincipal AuthUser user, @PathVariable UUID messageId) {
        messageService.delete(messageId, user.id());
    }
}
