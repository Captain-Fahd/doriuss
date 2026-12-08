package io.github.cptfahd.backend.realtime;

import io.github.cptfahd.backend.servers.MembershipRepository;
import jakarta.annotation.PreDestroy;
import lombok.RequiredArgsConstructor;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.data.redis.core.StringRedisTemplate;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Service;

import java.time.Clock;
import java.time.Duration;
import java.util.*;

/**
 * Who is online, kept in Redis so every backend instance sees the same answer.
 * <p>
 * A user is online while they have at least one open STOMP session on any instance. Each session is
 * stored as {@code instanceId:sessionId} in the user's set. Instances send a heartbeat; when one stops
 * (a crash, a kill -9), another instance's sweep removes its sessions, so users don't stay online forever.
 * <p>
 * Online/offline changes go to every server the user belongs to as a {@code presence} event.
 */
@Service
@RequiredArgsConstructor
public class PresenceService {

    private static final Logger log = LoggerFactory.getLogger(PresenceService.class);
    private static final String INSTANCES = "presence:instances";
    static final Duration HEARTBEAT = Duration.ofSeconds(10);
    static final Duration INSTANCE_TIMEOUT = Duration.ofSeconds(30);

    private final StringRedisTemplate redis;
    private final RealtimeBroadcaster broadcaster;
    private final MembershipRepository memberships;
    private final Clock clock = Clock.systemUTC();
    private final String instanceId = UUID.randomUUID().toString();

    public void connected(UUID userId, String sessionId) {
        heartbeat();
        String key = userKey(userId);
        Long added = redis.opsForSet().add(key, instanceId + ":" + sessionId);
        redis.opsForSet().add(instanceUsersKey(instanceId), userId.toString());
        if (added != null && added == 1 && Objects.equals(redis.opsForSet().size(key), 1L)) {
            announce(userId, true);
        }
    }

    public void disconnected(UUID userId, String sessionId) {
        String key = userKey(userId);
        Long removed = redis.opsForSet().remove(key, instanceId + ":" + sessionId);
        if (removed != null && removed == 1 && Objects.equals(redis.opsForSet().size(key), 0L)) {
            announce(userId, false);
        }
    }

    public boolean isOnline(UUID userId) {
        Long size = redis.opsForSet().size(userKey(userId));
        return size != null && size > 0;
    }

    /** The subset of {@code userIds} that is online, in the same order. */
    public List<UUID> online(Collection<UUID> userIds) {
        return userIds.stream().filter(this::isOnline).toList();
    }

    /** Tells the other instances this one is alive. */
    @Scheduled(fixedRateString = "PT10S")
    public void heartbeat() {
        redis.opsForZSet().add(INSTANCES, instanceId, clock.millis());
    }

    /** Clears the sessions of instances whose heartbeat has stopped. */
    @Scheduled(fixedRateString = "PT15S", initialDelayString = "PT15S")
    public void sweep() {
        double cutoff = clock.millis() - INSTANCE_TIMEOUT.toMillis();
        Set<String> dead = redis.opsForZSet().rangeByScore(INSTANCES, Double.NEGATIVE_INFINITY, cutoff);
        if (dead == null) return;
        for (String instance : dead) {
            if (!instance.equals(instanceId)) {
                log.info("Presence: clearing sessions of stopped instance {}", instance);
                clearInstance(instance);
            }
        }
    }

    /** On a clean shutdown, this instance's users go offline straight away instead of after the timeout. */
    @PreDestroy
    void shutdown() {
        try {
            clearInstance(instanceId);
        } catch (RuntimeException e) {
            log.debug("Presence cleanup on shutdown failed", e);
        }
    }

    private void clearInstance(String instance) {
        String usersKey = instanceUsersKey(instance);
        Set<String> users = Optional.ofNullable(redis.opsForSet().members(usersKey)).orElse(Set.of());
        String prefix = instance + ":";
        for (String user : users) {
            UUID userId = UUID.fromString(user);
            String key = userKey(userId);
            Set<String> sessions = Optional.ofNullable(redis.opsForSet().members(key)).orElse(Set.of());
            Object[] stale = sessions.stream().filter(s -> s.startsWith(prefix)).toArray();
            if (stale.length == 0) continue;
            redis.opsForSet().remove(key, stale);
            if (Objects.equals(redis.opsForSet().size(key), 0L)) {
                announce(userId, false);
            }
        }
        redis.delete(usersKey);
        redis.opsForZSet().remove(INSTANCES, instance);
    }

    private void announce(UUID userId, boolean online) {
        Map<String, Object> data = Map.of("userId", userId, "online", online);
        for (UUID serverId : memberships.findServerIdsByUserId(userId)) {
            broadcaster.send(Topics.server(serverId), "presence", data);
        }
    }

    String instanceId() {
        return instanceId;
    }

    private static String userKey(UUID userId) {
        return "presence:user:" + userId;
    }

    private static String instanceUsersKey(String instance) {
        return "presence:instance:" + instance + ":users";
    }
}
