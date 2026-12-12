package io.github.cptfahd.backend.servers.dto;

import jakarta.validation.constraints.NotNull;

import java.util.UUID;

public record OwnerRequest(@NotNull UUID userId) {
}
