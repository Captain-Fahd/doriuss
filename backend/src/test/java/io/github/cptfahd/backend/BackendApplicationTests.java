package io.github.cptfahd.backend;

import org.springframework.context.annotation.Import;
import io.github.cptfahd.backend.support.RedisContainerConfig;
import org.junit.jupiter.api.Test;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.testcontainers.context.ImportTestcontainers;
import org.springframework.boot.testcontainers.service.connection.ServiceConnection;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.web.service.registry.ImportHttpServices;
import org.testcontainers.containers.PostgreSQLContainer;
import org.testcontainers.junit.jupiter.Container;
import org.testcontainers.junit.jupiter.Testcontainers;


@Testcontainers
@ActiveProfiles("test")
@Import(RedisContainerConfig.class)
@SpringBootTest(properties = "spring.datasource.url=jdbc:h2:mem:testdb")
class BackendApplicationTests {

	@ServiceConnection
	@Container
	static PostgreSQLContainer<?> postgres = new PostgreSQLContainer<>("postgres:17");

	@Test
	void contextLoads() {
		postgres.start();
	}

}
