package io.github.cptfahd.backend.config;

import org.junit.jupiter.api.Test;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.security.crypto.bcrypt.BCryptPasswordEncoder;

import static org.junit.jupiter.api.Assertions.*;

@SpringBootTest
public class SecurityConfigTest {
    private final BCryptPasswordEncoder passwordEncoder = new BCryptPasswordEncoder();

    @Test
    void testBcryptEncryption() {
        String rawPassword = "Password123";
        String hashedPasswordOne = passwordEncoder.encode(rawPassword);
        String secondHashPassword = passwordEncoder.encode(rawPassword);

        assertNotEquals(hashedPasswordOne, secondHashPassword);
        assertTrue(hashedPasswordOne.matches(rawPassword));
        assertTrue(secondHashPassword.matches(rawPassword));

        assertNotNull(hashedPasswordOne);
        assertNotNull(secondHashPassword);
    }

}
