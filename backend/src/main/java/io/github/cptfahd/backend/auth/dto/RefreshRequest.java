package io.github.cptfahd.backend.auth.dto;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Size;

/** Body of refresh and logout: the device's refresh token. */
public record RefreshRequest(@NotBlank @Size(max = 128) String refreshToken) {
}
