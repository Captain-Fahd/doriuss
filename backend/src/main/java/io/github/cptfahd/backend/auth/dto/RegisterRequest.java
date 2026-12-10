package io.github.cptfahd.backend.auth.dto;

import jakarta.validation.constraints.Email;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Pattern;
import jakarta.validation.constraints.Size;

public record RegisterRequest(
        @NotBlank
        @Size(min = 3, max = 32)
        @Pattern(regexp = "^[A-Za-z0-9_.]+$", message = "may only contain letters, digits, '_' and '.'")
        String username,

        @Size(max = 64)
        String displayName,

        @NotBlank
        @Email
        @Size(max = 255)
        String email,

        @NotBlank
        @Size(min = 8, max = 72) // BCrypt only uses the first 72 bytes
        String password
) {
}
