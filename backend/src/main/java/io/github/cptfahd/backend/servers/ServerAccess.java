package io.github.cptfahd.backend.servers;

import io.github.cptfahd.backend.common.ApiException;
import lombok.RequiredArgsConstructor;
import org.springframework.stereotype.Component;

import java.util.UUID;

/**
 * Membership checks shared by the servers and channels features.
 * Non-members get a 404 rather than a 403 so they can't probe which servers exist.
 */
@Component
@RequiredArgsConstructor
public class ServerAccess {

    private final MembershipRepository memberships;

    /** @param notFoundField the field named in the 404, e.g. "server" or "channel" */
    public Membership requireMember(UUID serverId, UUID userId, String notFoundField) {
        return memberships.findByServerIdAndUserId(serverId, userId)
                .orElseThrow(() -> ApiException.notFound(notFoundField));
    }

    public Membership requireManager(UUID serverId, UUID userId, String notFoundField) {
        Membership membership = requireMember(serverId, userId, notFoundField);
        if (!membership.getRole().canManageServer()) {
            throw ApiException.forbidden("only the owner or an admin can do that");
        }
        return membership;
    }
}
