package io.github.cptfahd.backend.realtime;

import io.github.cptfahd.backend.auth.AuthUser;
import io.github.cptfahd.backend.servers.MembershipRepository;
import io.github.cptfahd.backend.servers.ServerAccess;
import lombok.RequiredArgsConstructor;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.RestController;

import java.util.List;
import java.util.UUID;

/** Who in a server is online right now. Changes after this arrive as presence events on the server topic. */
@RestController
@RequiredArgsConstructor
public class PresenceController {

    private final ServerAccess access;
    private final MembershipRepository memberships;
    private final PresenceService presence;

    public record PresenceResponse(List<UUID> online) {
    }

    @GetMapping("/api/v1/servers/{serverId}/presence")
    public PresenceResponse presence(@AuthenticationPrincipal AuthUser user, @PathVariable UUID serverId) {
        access.requireMember(serverId, user.id(), "server");
        List<UUID> members = memberships.findAllWithUserByServerId(serverId).stream()
                .map(m -> m.getUser().getId())
                .toList();
        return new PresenceResponse(presence.online(members));
    }
}
