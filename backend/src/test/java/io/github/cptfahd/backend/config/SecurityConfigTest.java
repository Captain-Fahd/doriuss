package io.github.cptfahd.backend.config;

import org.junit.jupiter.api.Test;
import org.springframework.security.crypto.bcrypt.BCryptPasswordEncoder;

import static org.junit.jupiter.api.Assertions.*;

public class SecurityConfigTest {
    private final BCryptPasswordEncoder passwordEncoder = new BCryptPasswordEncoder();

    @Test
    void testBcryptEncryption() {
        String rawPassword = "Password123";
        String hashedPasswordOne = passwordEncoder.encode(rawPassword);
        String secondHashPassword = passwordEncoder.encode(rawPassword);

        assertNotNull(hashedPasswordOne);
        assertNotNull(secondHashPassword);

        assertNotEquals(hashedPasswordOne, secondHashPassword);
        assertTrue(passwordEncoder.matches(rawPassword, hashedPasswordOne));
        assertTrue(passwordEncoder.matches(rawPassword, secondHashPassword));
        assertFalse(passwordEncoder.matches("wrong", hashedPasswordOne));
    }

}
