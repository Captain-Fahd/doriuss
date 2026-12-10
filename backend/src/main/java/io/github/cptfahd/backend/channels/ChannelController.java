package io.github.cptfahd.backend.channels;

import io.github.cptfahd.backend.auth.AuthUser;
import io.github.cptfahd.backend.channels.dto.ChannelResponse;
import io.github.cptfahd.backend.channels.dto.CreateChannelRequest;
import io.github.cptfahd.backend.channels.dto.RenameChannelRequest;
import jakarta.validation.Valid;
import lombok.RequiredArgsConstructor;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.*;

import java.util.List;
import java.util.UUID;

/** Channels are listed and created under their server, and addressed by their own id after that. */
@RestController
@RequestMapping("/api/v1")
@RequiredArgsConstructor
public class ChannelController {

    private final ChannelService channelService;

    @GetMapping("/servers/{serverId}/channels")
    public List<ChannelResponse> list(@AuthenticationPrincipal AuthUser user, @PathVariable UUID serverId) {
        return channelService.list(serverId, user.id());
    }

    @PostMapping("/servers/{serverId}/channels")
    @ResponseStatus(HttpStatus.CREATED)
    public ChannelResponse create(@AuthenticationPrincipal AuthUser user, @PathVariable UUID serverId,
                                  @Valid @RequestBody CreateChannelRequest request) {
        return channelService.create(serverId, user.id(), request);
    }

    @PatchMapping("/channels/{channelId}")
    public ChannelResponse rename(@AuthenticationPrincipal AuthUser user, @PathVariable UUID channelId,
                                  @Valid @RequestBody RenameChannelRequest request) {
        return channelService.rename(channelId, user.id(), request);
    }

    @DeleteMapping("/channels/{channelId}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void delete(@AuthenticationPrincipal AuthUser user, @PathVariable UUID channelId) {
        channelService.delete(channelId, user.id());
    }
}
