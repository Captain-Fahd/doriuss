package io.github.cptfahd.backend.servers;

import io.github.cptfahd.backend.auth.User;
import io.github.cptfahd.backend.auth.UserRepository;
import io.github.cptfahd.backend.common.ApiException;
import io.github.cptfahd.backend.servers.dto.MemberResponse;
import io.github.cptfahd.backend.servers.dto.ServerRequest;
import io.github.cptfahd.backend.servers.dto.ServerResponse;
import lombok.RequiredArgsConstructor;
import org.springframework.context.ApplicationEventPublisher;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.util.List;
import java.util.UUID;

@Service
@RequiredArgsConstructor
@Transactional
public class ServerService {

    private final ServerRepository servers;
    private final MembershipRepository memberships;
    private final UserRepository users;
    private final ServerAccess access;
    private final ApplicationEventPublisher events;

    @Transactional(readOnly = true)
    public List<ServerResponse> listForUser(UUID userId) {
        return servers.findAllByMemberId(userId).stream().map(ServerResponse::from).toList();
    }

    /** Creates the server with the caller as OWNER. Default channels come from a ServerCreatedEvent listener. */
    public ServerResponse create(UUID userId, ServerRequest request) {
        User owner = users.getReferenceById(userId);
        Server server = servers.save(Server.builder()
                .name(request.name().trim())
                .owner(owner)
                .inviteCode(newInviteCode())
                .build());
        memberships.save(Membership.builder().server(server).user(owner).role(MemberRole.OWNER).build());
        events.publishEvent(new ServerCreatedEvent(server.getId(), userId));
        return ServerResponse.from(server);
    }

    @Transactional(readOnly = true)
    public ServerResponse get(UUID serverId, UUID userId) {
        return ServerResponse.from(access.requireMember(serverId, userId, "server").getServer());
    }

    public ServerResponse rename(UUID serverId, UUID userId, ServerRequest request) {
        Server server = access.requireManager(serverId, userId, "server").getServer();
        server.setName(request.name().trim());
        events.publishEvent(new ServerChangedEvent(serverId, ServerChangedEvent.Kind.SERVER_UPDATED));
        return ServerResponse.from(server);
    }

    /** Channels and memberships go with it (ON DELETE CASCADE). */
    public void delete(UUID serverId, UUID userId) {
        Membership membership = access.requireMember(serverId, userId, "server");
        if (membership.getRole() != MemberRole.OWNER) {
            throw ApiException.forbidden("only the owner can delete a server");
        }
        servers.delete(membership.getServer());
        events.publishEvent(new ServerChangedEvent(serverId, ServerChangedEvent.Kind.SERVER_DELETED));
    }

    /** Joins by invite code. Joining a server you're already in is a no-op, not an error. */
    public ServerResponse join(String inviteCode, UUID userId) {
        Server server = servers.findByInviteCode(inviteCode).orElseThrow(() -> ApiException.notFound("invite"));
        if (!memberships.existsByServerIdAndUserId(server.getId(), userId)) {
            memberships.save(Membership.builder()
                    .server(server)
                    .user(users.getReferenceById(userId))
                    .role(MemberRole.MEMBER)
                    .build());
            events.publishEvent(new ServerChangedEvent(server.getId(), ServerChangedEvent.Kind.MEMBERS));
        }
        return ServerResponse.from(server);
    }

    public void leave(UUID serverId, UUID userId) {
        Membership membership = access.requireMember(serverId, userId, "server");
        if (membership.getRole() == MemberRole.OWNER) {
            throw ApiException.conflict("membership", "the owner can't leave; delete the server instead");
        }
        memberships.delete(membership);
        events.publishEvent(new MemberLeftEvent(serverId, userId));
        events.publishEvent(new ServerChangedEvent(serverId, ServerChangedEvent.Kind.MEMBERS));
    }

    @Transactional(readOnly = true)
    public List<MemberResponse> members(UUID serverId, UUID userId) {
        access.requireMember(serverId, userId, "server");
        return memberships.findAllWithUserByServerId(serverId).stream().map(MemberResponse::from).toList();
    }

    /** Makes a member an admin, or an admin a member. Owner only. */
    public MemberResponse setRole(UUID serverId, UUID ownerId, UUID userId, MemberRole role) {
        requireOwner(serverId, ownerId, "only the owner can change roles");
        if (role == MemberRole.OWNER) {
            throw ApiException.badRequest("role", "can't be OWNER; transfer ownership instead");
        }
        Membership target = requireTarget(serverId, userId);
        if (target.getRole() == MemberRole.OWNER) {
            throw ApiException.conflict("role", "the owner's role can't be changed");
        }
        if (target.getRole() != role) {
            target.setRole(role);
            events.publishEvent(new ServerChangedEvent(serverId, ServerChangedEvent.Kind.MEMBERS));
        }
        return MemberResponse.from(target);
    }

    /**
     * Removes someone from the server: the owner may remove anyone else, an admin only plain members.
     * They lose its live updates and calls at once, and the call key is replaced (as when someone leaves).
     * An invite lets them back in, so reset the code too if that matters.
     */
    public void removeMember(UUID serverId, UUID actorId, UUID userId) {
        Membership actor = access.requireMember(serverId, actorId, "server");
        if (actorId.equals(userId)) {
            throw ApiException.badRequest("member", "can't remove yourself; leave the server instead");
        }
        Membership target = requireTarget(serverId, userId);
        if (!actor.getRole().canRemove(target.getRole())) {
            throw ApiException.forbidden(actor.getRole() == MemberRole.ADMIN
                    ? "admins can only remove members"
                    : "only the owner or an admin can remove members");
        }
        memberships.delete(target);
        events.publishEvent(new MemberLeftEvent(serverId, userId));
        events.publishEvent(new MemberRemovedEvent(serverId, userId));
        events.publishEvent(new ServerChangedEvent(serverId, ServerChangedEvent.Kind.MEMBERS));
    }

    /** Hands the server to another member, who becomes OWNER; the old owner stays on as ADMIN. */
    public ServerResponse transferOwnership(UUID serverId, UUID ownerId, UUID userId) {
        Membership owner = requireOwner(serverId, ownerId, "only the owner can transfer ownership");
        if (ownerId.equals(userId)) {
            throw ApiException.badRequest("userId", "already owns the server");
        }
        Membership target = requireTarget(serverId, userId);
        owner.setRole(MemberRole.ADMIN);
        target.setRole(MemberRole.OWNER);
        Server server = owner.getServer();
        server.setOwner(target.getUser());
        events.publishEvent(new ServerChangedEvent(serverId, ServerChangedEvent.Kind.MEMBERS));
        events.publishEvent(new ServerChangedEvent(serverId, ServerChangedEvent.Kind.SERVER_UPDATED));
        return ServerResponse.from(server);
    }

    private Membership requireOwner(UUID serverId, UUID userId, String message) {
        Membership membership = access.requireMember(serverId, userId, "server");
        if (membership.getRole() != MemberRole.OWNER) throw ApiException.forbidden(message);
        return membership;
    }

    /** The member an action is about; 404 {@code {"member": ...}} if they aren't one. */
    private Membership requireTarget(UUID serverId, UUID userId) {
        return memberships.findByServerIdAndUserId(serverId, userId)
                .orElseThrow(() -> ApiException.notFound("member"));
    }

    /** Replaces the invite code; the old one stops working. */
    public ServerResponse resetInvite(UUID serverId, UUID userId) {
        Server server = access.requireManager(serverId, userId, "server").getServer();
        server.setInviteCode(newInviteCode());
        events.publishEvent(new ServerChangedEvent(serverId, ServerChangedEvent.Kind.SERVER_UPDATED));
        return ServerResponse.from(server);
    }

    private String newInviteCode() {
        String code;
        do {
            code = InviteCodes.generate(); // 57^8 codes: a collision is very unlikely, but cheap to rule out
        } while (servers.existsByInviteCode(code));
        return code;
    }
}
