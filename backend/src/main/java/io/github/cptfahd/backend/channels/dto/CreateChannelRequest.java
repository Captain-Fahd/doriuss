package io.github.cptfahd.backend.channels.dto;

import io.github.cptfahd.backend.channels.ChannelType;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;

public record CreateChannelRequest(
        @NotBlank
        @Size(max = 100)
        String name,

        @NotNull
        ChannelType type
) {
}
