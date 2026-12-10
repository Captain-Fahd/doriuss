package io.github.cptfahd.backend.common;

import org.springframework.http.HttpStatus;

/**
 * A request that failed for a reason the client should see, rendered by
 * {@link GlobalExceptionHandler} as {@code { "errors": { field: message } }} with {@link #getStatus()}.
 */
public class ApiException extends RuntimeException {
    private final HttpStatus status;
    private final String field;

    public ApiException(HttpStatus status, String field, String message) {
        super(message);
        this.status = status;
        this.field = field;
    }

    /** Also used when the caller may not see the resource, so its existence isn't leaked. */
    public static ApiException notFound(String field) {
        return new ApiException(HttpStatus.NOT_FOUND, field, "not found");
    }

    public static ApiException badRequest(String field, String message) {
        return new ApiException(HttpStatus.BAD_REQUEST, field, message);
    }

    public static ApiException forbidden(String message) {
        return new ApiException(HttpStatus.FORBIDDEN, "permission", message);
    }

    public static ApiException conflict(String field, String message) {
        return new ApiException(HttpStatus.CONFLICT, field, message);
    }

    public HttpStatus getStatus() {
        return status;
    }

    public String getField() {
        return field;
    }
}
