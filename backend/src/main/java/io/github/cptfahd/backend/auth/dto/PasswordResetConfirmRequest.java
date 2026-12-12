package io.github.cptfahd.backend.auth.dto;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Size;

/** The new password follows the registration rules (8–72 characters). */
public record PasswordResetConfirmRequest(@NotBlank @Size(max = 32) String code,
                                          @NotBlank @Size(min = 8, max = 72) String newPassword) {
}
