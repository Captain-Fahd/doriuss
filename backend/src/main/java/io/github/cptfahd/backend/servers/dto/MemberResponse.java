package io.github.cptfahd.backend.servers.dto;

import io.github.cptfahd.backend.servers.MemberRole;
import io.github.cptfahd.backend.servers.Membership;

import java.time.OffsetDateTime;
import java.util.UUID;

/** A server member as other members see them: no email. */
public record MemberResponse(UUID userId, String username, String displayName, MemberRole role,
                             OffsetDateTime joinedAt) {

    public static MemberResponse from(Membership membership) {
        var user = membership.getUser();
        return new MemberResponse(user.getId(), user.getUsername(), user.getDisplayName(),
                membership.getRole(), membership.getCreatedAt());
    }
}
