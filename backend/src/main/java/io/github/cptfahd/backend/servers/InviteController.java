package io.github.cptfahd.backend.servers;

import io.github.cptfahd.backend.auth.AuthUser;
import io.github.cptfahd.backend.servers.dto.ServerResponse;
import lombok.RequiredArgsConstructor;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.*;

@RestController
@RequestMapping("/api/v1/invites")
@RequiredArgsConstructor
public class InviteController {

    private final ServerService serverService;

    /** Accept an invite: join its server and get the server back. */
    @PostMapping("/{code}")
    public ServerResponse accept(@AuthenticationPrincipal AuthUser user, @PathVariable String code) {
        return serverService.join(code, user.id());
    }
}
