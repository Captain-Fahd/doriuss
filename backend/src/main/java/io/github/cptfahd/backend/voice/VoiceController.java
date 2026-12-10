package io.github.cptfahd.backend.voice;

import io.github.cptfahd.backend.auth.AuthUser;
import lombok.RequiredArgsConstructor;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RestController;

import java.util.List;
import java.util.Map;
import java.util.UUID;

@RestController
@RequiredArgsConstructor
public class VoiceController {

    private final VoiceService voice;

    public record RosterResponse(Map<UUID, List<UUID>> channels) {
    }

    /** A LiveKit URL and token for joining this voice channel. The client connects to LiveKit directly. */
    @PostMapping("/api/v1/channels/{channelId}/voice")
    public VoiceService.JoinResponse join(@AuthenticationPrincipal AuthUser user, @PathVariable UUID channelId) {
        return voice.join(channelId, user);
    }

    /** The server's current call key. Fetched again when voice.key.rotated arrives. */
    @GetMapping("/api/v1/servers/{serverId}/voice/key")
    public VoiceKeys.VoiceKey key(@AuthenticationPrincipal AuthUser user, @PathVariable UUID serverId) {
        return voice.key(serverId, user.id());
    }

    /** Who is in each of the server's voice channels. Changes arrive as voice.changed on the server topic. */
    @GetMapping("/api/v1/servers/{serverId}/voice")
    public RosterResponse roster(@AuthenticationPrincipal AuthUser user, @PathVariable UUID serverId) {
        return new RosterResponse(voice.roster(serverId, user.id()));
    }
}
