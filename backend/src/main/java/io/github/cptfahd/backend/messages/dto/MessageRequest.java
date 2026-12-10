package io.github.cptfahd.backend.messages.dto;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Size;

/** Used to send and to edit. Leading and trailing whitespace is removed before saving. */
public record MessageRequest(@NotBlank @Size(max = 4000) String content) {
}
