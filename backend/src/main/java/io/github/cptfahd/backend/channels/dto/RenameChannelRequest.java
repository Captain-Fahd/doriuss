package io.github.cptfahd.backend.channels.dto;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Size;

public record RenameChannelRequest(
        @NotBlank
        @Size(max = 100)
        String name
) {
}
