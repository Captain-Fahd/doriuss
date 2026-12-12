package io.github.cptfahd.backend.auth.dto;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Size;

/** @param deviceName shown in the user's device list, e.g. "Linux · desk"; optional */
public record LoginRequest(@NotBlank @Size(max = 255) String email,
                           @NotBlank @Size(max = 72) String password,
                           @Size(max = 100) String deviceName) {
}
