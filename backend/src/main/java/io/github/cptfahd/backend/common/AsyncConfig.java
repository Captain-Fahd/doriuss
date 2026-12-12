package io.github.cptfahd.backend.common;

import org.springframework.context.annotation.Configuration;
import org.springframework.scheduling.annotation.EnableAsync;

/** For work the caller shouldn't wait on, such as sending email. */
@Configuration
@EnableAsync
public class AsyncConfig {
}
