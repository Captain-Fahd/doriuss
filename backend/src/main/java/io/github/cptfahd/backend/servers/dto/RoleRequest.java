package io.github.cptfahd.backend.servers.dto;

import io.github.cptfahd.backend.servers.MemberRole;
import jakarta.validation.constraints.NotNull;

/** ADMIN or MEMBER; ownership moves with {@code PUT /servers/{id}/owner} instead. */
public record RoleRequest(@NotNull MemberRole role) {
}
