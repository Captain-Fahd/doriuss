package io.github.cptfahd.backend.servers.dto;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Size;

/** Body for creating or renaming a server. */
public record ServerRequest(
        @NotBlank
        @Size(max = 100)
        String name
) {
}
