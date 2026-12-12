package io.github.cptfahd.backend.auth;

import io.github.cptfahd.backend.auth.dto.SessionResponse;
import lombok.RequiredArgsConstructor;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.*;

import java.util.List;
import java.util.UUID;

/** The signed-in user's devices. */
@RestController
@RequestMapping("/api/v1/sessions")
@RequiredArgsConstructor
public class SessionController {

    private final SessionService sessionService;

    @GetMapping
    public List<SessionResponse> list(@AuthenticationPrincipal AuthUser user) {
        return sessionService.list(user.id(), user.sessionId());
    }

    /** Signs one device out (this one too, if it names itself). */
    @DeleteMapping("/{sessionId}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void revoke(@AuthenticationPrincipal AuthUser user, @PathVariable UUID sessionId) {
        sessionService.revoke(user.id(), sessionId);
    }

    /** "Sign out everywhere else": every device but the one asking. */
    @DeleteMapping
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void revokeOthers(@AuthenticationPrincipal AuthUser user) {
        sessionService.revokeAllExcept(user.id(), user.sessionId());
    }
}
