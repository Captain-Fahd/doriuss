package io.github.cptfahd.backend.auth;

import org.springframework.context.annotation.Import;
import io.github.cptfahd.backend.support.RedisContainerConfig;
import jakarta.transaction.Transactional;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.data.jpa.test.autoconfigure.DataJpaTest;
import org.springframework.boot.jdbc.test.autoconfigure.AutoConfigureTestDatabase;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.testcontainers.service.connection.ServiceConnection;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.test.context.ActiveProfiles;
import org.testcontainers.containers.PostgreSQLContainer;
import org.testcontainers.junit.jupiter.Container;
import org.testcontainers.junit.jupiter.Testcontainers;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;


//@DataJpaTest
@AutoConfigureTestDatabase(replace = AutoConfigureTestDatabase.Replace.NONE)
@Testcontainers
@ActiveProfiles("test")
@Import(RedisContainerConfig.class)
@SpringBootTest(properties = "spring.datasource.url=jdbc:h2:mem:testdb")
@Transactional
public class UserRepositoryTest {
    @Autowired
    UserRepository userRepository;

    @Container
    @ServiceConnection
    static PostgreSQLContainer<?> postgres = new PostgreSQLContainer<>("postgres:17");

    private static User newUser(String username, String email) {
        return User.builder()
                .username(username)
                .displayName("John Doe")
                .email(email)
                .passwordHash("hashed-password")
                .build();
    }

    @Test
    void saveNewUser() {
        User saved = userRepository.saveAndFlush(newUser("JohnDoe", "John.Doe@Example.com"));

        assertThat(saved.getId()).isNotNull();
        assertThat(saved.getUsername()).isEqualTo("johndoe");
        assertThat(saved.getEmail()).isEqualTo("john.doe@example.com");
        assertThat(saved.getDisplayName()).isEqualTo("John Doe");
        assertThat(saved.getCreatedAt()).isNotNull();
        assertThat(saved.getUpdatedAt()).isEqualTo(saved.getCreatedAt());
        assertThat(userRepository.findById(saved.getId())).isPresent();
    }

    @Test
    void findByEmailReturnsSavedUser() {
        User saved = userRepository.saveAndFlush(newUser("johndoe", "john@example.com"));

        assertThat(userRepository.findByEmail("john@example.com"))
                .isPresent()
                .get()
                .extracting(User::getId)
                .isEqualTo(saved.getId());
    }

    @Test
    void existsByEmailAndUsernameReturnTrueForSavedUser() {
        userRepository.saveAndFlush(newUser("johndoe", "john@example.com"));

        assertThat(userRepository.existsByEmail("john@example.com")).isTrue();
        assertThat(userRepository.existsByUsername("johndoe")).isTrue();
    }

    @Test
    void savingDuplicateEmailFails() {
        userRepository.saveAndFlush(newUser("johndoe", "john@example.com"));

        assertThatThrownBy(() -> userRepository.saveAndFlush(newUser("janedoe", "john@example.com")))
                .isInstanceOf(DataIntegrityViolationException.class);
    }

}
