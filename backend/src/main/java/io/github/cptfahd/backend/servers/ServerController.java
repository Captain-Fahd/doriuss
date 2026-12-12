package io.github.cptfahd.backend.servers;

import io.github.cptfahd.backend.auth.AuthUser;
import io.github.cptfahd.backend.servers.dto.MemberResponse;
import io.github.cptfahd.backend.servers.dto.OwnerRequest;
import io.github.cptfahd.backend.servers.dto.RoleRequest;
import io.github.cptfahd.backend.servers.dto.ServerRequest;
import io.github.cptfahd.backend.servers.dto.ServerResponse;
import jakarta.validation.Valid;
import lombok.RequiredArgsConstructor;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.*;

import java.util.List;
import java.util.UUID;

@RestController
@RequestMapping("/api/v1/servers")
@RequiredArgsConstructor
public class ServerController {

    private final ServerService serverService;

    /** The servers the caller belongs to. */
    @GetMapping
    public List<ServerResponse> list(@AuthenticationPrincipal AuthUser user) {
        return serverService.listForUser(user.id());
    }

    @PostMapping
    @ResponseStatus(HttpStatus.CREATED)
    public ServerResponse create(@AuthenticationPrincipal AuthUser user, @Valid @RequestBody ServerRequest request) {
        return serverService.create(user.id(), request);
    }

    @GetMapping("/{serverId}")
    public ServerResponse get(@AuthenticationPrincipal AuthUser user, @PathVariable UUID serverId) {
        return serverService.get(serverId, user.id());
    }

    @PatchMapping("/{serverId}")
    public ServerResponse rename(@AuthenticationPrincipal AuthUser user, @PathVariable UUID serverId,
                                 @Valid @RequestBody ServerRequest request) {
        return serverService.rename(serverId, user.id(), request);
    }

    @DeleteMapping("/{serverId}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void delete(@AuthenticationPrincipal AuthUser user, @PathVariable UUID serverId) {
        serverService.delete(serverId, user.id());
    }

    @GetMapping("/{serverId}/members")
    public List<MemberResponse> members(@AuthenticationPrincipal AuthUser user, @PathVariable UUID serverId) {
        return serverService.members(serverId, user.id());
    }

    /** Leave the server. */
    @DeleteMapping("/{serverId}/members/me")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void leave(@AuthenticationPrincipal AuthUser user, @PathVariable UUID serverId) {
        serverService.leave(serverId, user.id());
    }

    /** Make someone an admin or a member again. Owner only. */
    @PatchMapping("/{serverId}/members/{userId}")
    public MemberResponse setRole(@AuthenticationPrincipal AuthUser user, @PathVariable UUID serverId,
                                  @PathVariable UUID userId, @Valid @RequestBody RoleRequest request) {
        return serverService.setRole(serverId, user.id(), userId, request.role());
    }

    /** Remove someone from the server. ("me" is matched by {@link #leave} first.) */
    @DeleteMapping("/{serverId}/members/{userId}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void removeMember(@AuthenticationPrincipal AuthUser user, @PathVariable UUID serverId,
                             @PathVariable UUID userId) {
        serverService.removeMember(serverId, user.id(), userId);
    }

    /** Hand the server to another member. Owner only; the old owner becomes an admin. */
    @PutMapping("/{serverId}/owner")
    public ServerResponse transferOwnership(@AuthenticationPrincipal AuthUser user, @PathVariable UUID serverId,
                                            @Valid @RequestBody OwnerRequest request) {
        return serverService.transferOwnership(serverId, user.id(), request.userId());
    }

    /** Issue a new invite code, invalidating the old one. */
    @PostMapping("/{serverId}/invite")
    public ServerResponse resetInvite(@AuthenticationPrincipal AuthUser user, @PathVariable UUID serverId) {
        return serverService.resetInvite(serverId, user.id());
    }
}
