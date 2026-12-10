package io.github.cptfahd.backend.servers;

public enum MemberRole {
    OWNER,
    ADMIN,
    MEMBER;

    /** May rename the server, manage channels and reset the invite code. */
    public boolean canManageServer() {
        return this != MEMBER;
    }
}
