package io.github.cptfahd.backend.auth;

/** Thrown when a unique user field (username or email) is already taken. */
public class DuplicateFieldException extends RuntimeException {
    private final String field;

    public DuplicateFieldException(String field, String message) {
        super(message);
        this.field = field;
    }

    public String getField() {
        return field;
    }
}
