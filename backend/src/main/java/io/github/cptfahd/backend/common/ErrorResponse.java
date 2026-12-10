package io.github.cptfahd.backend.common;

import java.util.Map;

/** The single error shape for every API error: { "errors": { "field": "message" } }. */
public record ErrorResponse(Map<String, String> errors) {

    public static ErrorResponse of(String field, String message) {
        return new ErrorResponse(Map.of(field, message));
    }
}
