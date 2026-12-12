package io.github.cptfahd.backend.servers;

public enum MemberRole {
    OWNER,
    ADMIN,
    MEMBER;

    /** May rename the server, manage channels, reset the invite code and remove members. */
    public boolean canManageServer() {
        return this != MEMBER;
    }

    /** The owner may remove anyone else; an admin only plain members. */
    public boolean canRemove(MemberRole target) {
        return switch (this) {
            case OWNER -> target != OWNER;
            case ADMIN -> target == MEMBER;
            case MEMBER -> false;
        };
    }
}
