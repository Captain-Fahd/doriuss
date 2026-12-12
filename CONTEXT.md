# Doriuss — Project Context

Orientation for anyone (human or AI) picking up this repo: what it is, where it stands, and what doesn't match the plan.

*Snapshot: 2026-12-12, on branch `feat/phase6-harden`, from `main` (which has Phases 1–5; Phase 5 merged in #21). Update "Current state" and "Known issues" as work lands.*

**Where to look for what**

| Document | Use it for |
|---|---|
| `README.md` | Public summary of the project |
| `IMPLEMENTATION_PLAN.md` | Full roadmap, domain model, architecture principles |
| `PHASE_1_TASKS.md` | Task-by-task breakdown of the current phase (B1–B11, F1–F8) |
| `RUNNING.md` | How to run it on Linux (development) |
| `DEPLOY.md` | How to put it on a VPS for friends (Caddy, LiveKit Cloud, backups) |
| This file | Current state, decisions that override the above, known issues |

---

## What it is

A self-hosted, extensible Discord-style platform: text chat, voice channels (up to ~10 people), screen sharing, and optional camera, organised into servers and channels.

It is a solo project, budgeted at 6–8 hours/week over ~30–36 weeks, and doubles as a learning exercise. The plan docs deliberately describe tasks and resources without giving code, so the owner can write the implementation themselves. Explain and guide unless asked to implement.

## Architecture

```
Flutter client
  ├── REST      → auth, CRUD, message history
  ├── WebSocket → live messages, presence, typing (STOMP)
  └── LiveKit   → voice / video / screen share

Spring Boot backend → PostgreSQL, Redis
LiveKit             → media (client ↔ LiveKit directly)
```

**The backend never touches audio or video bytes.** It mints scoped LiveKit access tokens and reacts to LiveKit webhooks.

Planned principles (`IMPLEMENTATION_PLAN.md` §4):

1. Package by feature, not by layer.
2. Version the API from the start (`/api/v1/...`).
3. Emit internal events for side effects (`ApplicationEventPublisher` first).
4. Repository pattern on the client: widgets never call HTTP or WebSocket directly.

## Stack: actual vs planned

| Layer | In the repo now | Planned, not yet present |
|---|---|---|
| Backend | Java 21, Spring Boot **4.1.0**, Maven wrapper | |
| Data | PostgreSQL 17 (Compose), Spring Data JPA, Flyway; Redis 7 (presence, typing, voice rosters, event relay) | |
| Auth | Spring Security 7, BCrypt, JJWT 0.13.0: 15-minute HS256 access tokens tied to revocable sessions, rotating refresh tokens; password reset by email (Spring Mail) | |
| Abuse limits | Fixed-window rate limits in Redis (per IP and per account) | |
| Other backend | Validation starter, Lombok, devtools, WebSocket + STOMP (simple broker); Testcontainers (Postgres, Redis) for tests | |
| Client | Flutter, Dart `^3.12.2`, `http`, `flutter_secure_storage`, `go_router`, `flutter_riverpod` 3.5, `stomp_dart_client` 3, `livekit_client` 2.15 (+ `flutter_webrtc` for per-track volume) | |
| Media | LiveKit server 1.13 in Compose for development (`livekit/livekit.yaml`) | LiveKit Cloud (needs a project), self-hosting with TURN (Phase 7) |
| Deploy | `backend/Dockerfile`; `docker-compose.yml` for development (app + db + redis + livekit + mailpit); `deploy/` for production (Caddy + app + db + redis, LiveKit Cloud), `prod` profile with JSON logs | A real VPS run |

**Decisions that override the older docs**

- **Spring Boot is 4.1.0**, not the 3.x stated in the README and plan. That means Spring Security 7 and Hibernate 7, so tutorials written for older versions may not apply. `WebSecurityConfigurerAdapter` is gone.
- **Client state is Riverpod 3 (`flutter_riverpod`, no code generation) since Phase 2.** Phase 1 used `ChangeNotifier` + `provider`; that was migrated and `provider` removed. Automatic retry of failed providers is turned off in `main.dart`, because the UI shows its own Retry.
- **Phase 2 is implemented by Claude at the owner's request**, unlike Phase 1's guide-only approach. There is no `PHASE_2_TASKS.md`; this file records the decisions.
- **No LiveKit server SDK.** Join tokens and webhook checks are plain HS256 JWTs, signed and verified with JJWT, which the backend already uses.
- **Sessions replaced Phase 1's single 7-day token in Phase 6** (see Phase 6 below). Old tokens are refused, so everyone logs in once after updating.

## Repository layout

```
backend/                              Spring Boot app (io.github.cptfahd.backend)
  src/main/java/.../
    BackendApplication.java
    auth/                             User, UserRepository, AuthController (/register, /login, /refresh,
                                      /logout, /password-reset), AuthService, JwtService, AccessTokenAuthenticator,
                                      JwtAuthenticationFilter, AuthUser; AuthSession + SessionService +
                                      SessionController (devices); PasswordReset + PasswordResetService/Mailer;
                                      RefreshTokens (random secrets and their hashes), dto/
    ratelimit/                        RateLimiter (Redis counters), RateLimitFilter (per-IP rules)
    users/UserController.java         GET /api/v1/users/me, PUT /api/v1/users/me/password
    servers/                          Server, Membership (MemberRole), ServerAccess (membership checks),
                                      ServerService, ServerController, InviteController, ServerCreatedEvent,
                                      ServerChangedEvent, dto/
    channels/                         Channel (ChannelType), ChannelService (+ default channels on
                                      ServerCreatedEvent), ChannelController, dto/
    messages/                         Message, MessageRepository (cursor paging), MessageService, MessageController,
                                      MessageEvent, dto/
    realtime/                         WebSocketConfig (/ws), StompAuthInterceptor, SubscribeReceipts, Topics,
                                      RealtimeBroadcaster → Redis → RedisRelay → STOMP, MessageEventRelay,
                                      ServerEventRelay, PresenceService/Controller, SessionEvents, TypingController,
                                      LiveSessions (open sockets, their sessions and subscriptions) + ControlRelay
                                      (close revoked sockets, unsubscribe removed members, via Redis)
    voice/                            LiveKitProperties, LiveKitTokens (join, webhook and server-API tokens),
                                      LiveKitRooms (remove participants, delete rooms), VoiceKeys, VoiceRoster
                                      (Redis), VoiceService, VoiceController, LiveKitWebhookController
    common/                           GlobalExceptionHandler, ErrorResponse ({ "errors": {...} }),
                                      ApiException (404/403/409 in that shape), TimeConfig (Clock), AsyncConfig
    config/SecurityConfig.java        filter chain, CORS, AuthenticationManager, BCrypt
    web/PingController.java           GET /api/v1/ping (authenticated)
  src/main/resources/application.properties, application-prod.properties
  src/main/resources/db/migration/    V1 users, V2 display_name, V3 display_name NOT NULL,
                                      V4 servers + memberships + channels, V5 messages, V6 voice_keys,
                                      V7 sessions, V8 password_resets
  Dockerfile
  requests.http                       manual requests (IntelliJ HTTP Client): checkpoint, servers, channels, messages
client/                               Flutter app, Windows target first
  lib/main.dart                       ProviderContainer (retry off) → checkStoredAuth → DoriussApp
  lib/router.dart                     routerProvider: go_router routes and the authRedirect guard
  lib/core/                           ApiClient (renews tokens), typed exceptions, TokenStorage (AuthTokens),
                                      device_name.dart, API_BASE_URL,
                                      providers.dart (tokenStorage/apiClient), describeError(),
                                      theme.dart (Palette, buildTheme), brand.dart (shared visuals)
  lib/auth/                           models, AuthRepository (also devices, password), AuthNotifier + authProvider
                                      (sealed AuthState), login/register/forgot-password screens, validators
  lib/servers/                        models, ServerRepository, serversProvider (+ serverProvider,
                                      membersProvider, myRoleProvider, canManageServerProvider, isOwnerProvider)
  lib/channels/                       models, ChannelRepository, channelsProvider (family), ServerPane/ChannelView
  lib/realtime/                       Realtime interface + StompRealtime, Topics, realtimeProvider,
                                      realtimeStatusProvider, serverLiveUpdatesProvider
  lib/messages/                       models, MessageRepository, messagesProvider (family), typingProvider,
                                      MessagePane (list, MessageTile, Composer), time_format
  lib/servers/presence_notifier.dart  presenceProvider (family): online member ids
  lib/voice/                          VoiceEngine interface + LiveKitVoiceEngine, VoiceRepository,
                                      voiceSessionProvider (the one call), voiceRosterProvider (family),
                                      VoicePane (lobby, call, volume), VoiceBar, VoiceRosterRows
  shell.nix                           NixOS build/run environment (Flutter, libsecret, WebRTC's libraries)
  lib/shell/                          AppShell layout, ServerRail, ChannelSidebar, MemberList (+ member menus,
                                      Members dialog), AccountDialog (devices, password), dialogs
  lib/home/                           HomePane + pingProvider
  lib/ping.dart                       Ping model, the hand-written fromJson pattern to follow
  test/                               unit + widget tests against an in-memory FakeBackend (which also
                                      publishes live events to a FakeRealtime); test_app.dart wires both
docker-compose.yml                    development: app (:8000, or $APP_PORT) + db (host :5433) + redis (host :6380)
                                      + livekit (:7880 ws, :7881 tcp, :7882 udp) + mailpit (inbox on :8025)
deploy/                               production: docker-compose.yml (caddy + app + db + redis), Caddyfile, .env.example
livekit/livekit.yaml                  local LiveKit config: ports and the webhook to the app (keys come from .env)
```

## Requirements (decided 2026-12-10)

- **Audience:** a few trusted friends (under ~20). Invite codes are enough; moderation stays light.
- **Hosting (Phase 6):** a rented VPS for the backend behind Caddy (HTTPS), and LiveKit Cloud for media.
- **Security features wanted:** revocable sessions (refresh tokens, "log out everywhere", device list), password reset by email, and end-to-end encrypted calls. Two-factor auth is not planned.
- **Order:** Phase 5 (screen share and video) with E2EE, then Phase 6 (hardening and deploy). Both are written.
- **Admin roles (asked for with Phase 6):** owners make members admins and can hand the server over; owners and admins remove members.

**Phase 5 scope**

- Linux and Windows. Windows can't be tested from the development machine.
- Share a chosen window or a whole screen. On Wayland, the desktop's own portal dialog does the choosing (libwebrtc uses PipeWire's ScreenCast portal).
- System audio with a share: Windows records the shared window's app, or everything but Doriuss for a whole screen; Linux can only record everything the speakers play (see known issue 13).
- Up to 1080p at 30fps for screen share; 720p for camera by default.
- Several people can share at once; the call view has a grid and a spotlight, and you choose whose screen is big.
- Optional camera.
- **E2EE for voice, video and screen share, in this phase.**

**E2EE design (adopted 2026-12-11: backend-issued keys).** LiveKit's shared-key E2EE: media is encrypted on the sender's device and decrypted on the receivers', so the media server (LiveKit Cloud) only relays ciphertext. The backend creates a random key for each server (shared by its voice channels) and gives it, over the same authenticated request as the join token, only to members. A new key (a new key index) replaces it whenever someone leaves the server, so a former member can't decrypt new calls. Trade-off: **whoever runs the backend could get the keys**. That is acceptable for a group whose own member runs the server, and it protects against the media provider. Keys exchanged between clients alone (MLS-style) would also remove the backend from the trust, at much greater complexity. The backend still sees who is in which call, and when.

## Current state

### Phase 6 (in progress on `feat/phase6-harden`)

Hardening, deployment and admin roles: 110 backend tests and 80 client tests. Checked against the Compose stack: login, refresh rotation, a replayed refresh token revoking its session, a reset code arriving in Mailpit and working once, a 429 with `Retry-After` after 10 bad logins, and LiveKit accepting the backend's server-API token. Both Compose files and the Caddyfile validate. Not yet run on a real VPS, with LiveKit Cloud, or by hand in the GUI.

**API additions**

| Method & path | Does |
|---|---|
| `POST /api/v1/auth/login` `{email, password, deviceName?}` | Now `{accessToken, refreshToken, expiresIn, id, username, displayName, email}` and starts a session |
| `POST /api/v1/auth/refresh` `{refreshToken}` | Public. `{accessToken, refreshToken, expiresIn}`; the old refresh token stops working. 401 `{"session": ...}` once the session has ended |
| `POST /api/v1/auth/logout` `{refreshToken}` | Public. Ends that session (204, also for unknown tokens) |
| `POST /api/v1/auth/password-reset` `{email}` | Public. Always 202; emails a code if the address has an account. 503 `{"email": ...}` with no mail server set up |
| `POST /api/v1/auth/password-reset/confirm` `{code, newPassword}` | Public. 204, and every session ends. 400 `{"code": "is wrong or has expired"}` |
| `GET /api/v1/sessions` | This account's active devices: `[{id, deviceName, lastIp, createdAt, lastUsedAt, current}]` |
| `DELETE /api/v1/sessions/{id}` / `DELETE /api/v1/sessions` | Sign out one device (404 if not yours) / every device but this one |
| `PUT /api/v1/users/me/password` `{currentPassword, newPassword}` | 204; other devices are signed out. 400 `{"currentPassword": "is incorrect"}` |
| `PATCH /api/v1/servers/{id}/members/{userId}` `{role}` | Owner only: `ADMIN` or `MEMBER`. `OWNER` is 400; the owner's own role is 409 |
| `DELETE /api/v1/servers/{id}/members/{userId}` | Owner removes anyone else; admin removes plain members only (else 403). Yourself: 400 |
| `PUT /api/v1/servers/{id}/owner` `{userId}` | Owner only. The member becomes OWNER, the old owner ADMIN; returns the server |

Any endpoint can answer **429** `{"errors": {"rate": ...}}` with `Retry-After`. New topic: `SUBSCRIBE /topic/users/{id}` (only your own), event `server.removed` `{serverId}`.

**Decisions**

- **Sessions.** A `sessions` row per signed-in device (V7). Access tokens are 15-minute JWTs with a `sid` claim, and every REST request and STOMP CONNECT checks that session is still active (one indexed lookup, which replaces the old user lookup), so revoking takes effect at once rather than at expiry. Refresh tokens are 256 random bits; only their SHA-256 is stored. Each refresh swaps them (rotation) and slides the 30-day expiry. A refresh token that was already swapped coming back means it was copied: the session is revoked (stays revoked: `noRollbackFor`).
- **Revoking closes sockets.** `SessionsRevokedEvent` → Redis `doriuss:control` → every instance's `LiveSessions` closes that session's WebSockets (1008). The client's reconnect then can't renew, and it signs out with "You were signed out".
- **Client renewal.** `ApiClient` renews an access token within 60 s of its `exp` (read from the JWT, not verified), and once after a 401; one refresh runs at a time, and concurrent callers share it. The WebSocket asks for a current token before each connect and forces a renewal after a refused CONNECT. Logging out calls `/auth/logout`, then forgets the tokens even if offline. Tokens are stored as one JSON value in secure storage; the old single-token key is deleted.
- **Password reset.** 12-character codes from a 32-letter alphabet without look-alikes, shown as `XXXX-XXXX-XXXX` (60 bits); case, spaces and dashes are ignored. 30 minutes, single use, hashed at rest (V8), and a new request replaces older codes. The answer is the same whether or not the address exists, and the email goes out after commit on another thread. A reset ends every session. Development email goes to Mailpit.
- **Changing the password** needs the current one and signs out every other device.
- **Rate limits** (Redis, fixed windows, per IP unless noted): login 10/min, plus 20 per 15 min per account from any address; register 5/h; refresh 30/min; reset requests 5/h, plus 3/h per address; reset confirmations 10/h; password changes 10/h; invite joins 20/h; the LiveKit webhook 600/min; everything else 600/min. Redis being down lets requests through. Tests turn limits off except `RateLimitTest`.
- **Client IPs behind Caddy.** The `prod` profile sets `server.forward-headers-strategy=native`: Tomcat takes `X-Forwarded-For` only from private addresses, and Caddy overwrites whatever the client sent. The app's port is never published in production.
- **Roles.** OWNER > ADMIN > MEMBER. Admins do everything managers did (rename, channels, invite reset, delete any message) and may remove plain members. Only the owner changes roles, transfers ownership (the old owner becomes ADMIN) and deletes the server. Admins can leave; the owner must transfer or delete.
- **Removing a member** publishes `MemberLeftEvent` (as leaving does: the call key is replaced) plus `MemberRemovedEvent`. After commit, the removed user is told on `/topic/users/{id}`, and every instance drops their subscriptions to the server's and its channels' topics (`LiveSessions` → the broker's subscription registry). This also happens when someone leaves.
- **Ending calls.** The backend now uses LiveKit's server API (`LiveKitRooms`, Twirp over HTTP with a 1-minute `roomAdmin`/`roomCreate` token): someone who leaves or is removed is taken out of the server's calls, and deleting a voice channel deletes its room. Best effort; failures are logged. `LIVEKIT_API_URL` is where the backend reaches it (Compose: `http://livekit:7880`; default: `LIVEKIT_URL` with http(s)).
- **Client roles.** `myRoleProvider` reads the member list (refetched on `members.changed`, so promotions show live), falling back to `ownerId` while it loads. Members get a ⋯ menu where the signed-in user may act on them; narrow windows reach the list through **Members** in the server menu. Only the owner sees **Delete server**.
- **CORS is closed by default**: the apps aren't browsers. `APP_CORS_ALLOWED_ORIGINS` opens it for a web client.
- **Production** (`deploy/`): Caddy 2.10 with automatic HTTPS, HSTS, no-sniff, no-referrer, a 1 MB body limit; the app, Postgres and Redis unpublished; Redis with a password; JSON (ECS) logs; `restart: unless-stopped`. Media goes to LiveKit Cloud.

**Next step:** a real deployment (VPS, domain, LiveKit Cloud project, SMTP account), then a two-person call over the internet, then Windows.

### Phase 5 (merged to `main` in #21)

End-to-end encrypted calls with camera and screen share: 71 backend tests and 65 client tests. Against the Compose stack: a member's join returns a 256-bit key, LiveKit accepts the token with the wider grants, a member leaving replaces the key (index 0 → 1) and the leaver gets 404 for the new one. The desktop app builds and starts on NixOS with PipeWire available for Wayland capture. A real call with video, Windows, and LiveKit Cloud are untried.

**API additions** (token required; 404 for non-members)

| Method & path | Does |
|---|---|
| `POST /api/v1/channels/{id}/voice` | Now `{url, token, room, e2ee: {key, keyIndex}}` |
| `GET /api/v1/servers/{id}/voice/key` | `{key, keyIndex}`: the server's current call key |

New server-topic event: `voice.key.rotated` `{serverId}`. It carries no key; clients in a call fetch it.

**Decisions**

- **One key per server** (`voice_keys`, migration V6), 32 random bytes from `SecureRandom`, base64url. Made on first join. **Leaving the server replaces it** in the same transaction (`MemberLeftEvent` → `VoiceKeys.onMemberLeft`), and `generation` goes up by one; the key's `keyIndex` is `generation mod 16`, its slot in LiveKit's key ring, so frames sealed with the old key still open during the switch. Deleting the server deletes its key.
- **No key, no call.** The client refuses a join response without a usable key rather than falling back to unencrypted media.
- **Rotation reaches calls in progress**: on `voice.key.rotated` the client fetches the new key and switches to its index. The person who left can't fetch it (404), so even if LiveKit kept them connected they would only receive ciphertext (since Phase 6 they are also removed from the call).
- **Undecryptable media is visible**: LiveKit's per-track E2EE state marks the tile with an open lock ("one of you may need to rejoin").
- **Grants**: microphone, camera, `screen_share` and `screen_share_audio`; still no data messages.
- **Quality**: camera 720p; screen 1080p up to 30fps at up to 4 Mbps.
- **Choosing what to share**: on Wayland the desktop's portal dialog (libwebrtc talks to PipeWire's ScreenCast portal); on X11 and Windows LiveKit's own picker of screens and windows.
- **Computer audio**: on by default on Windows. On Linux, where it would also send the call back to everyone, sharing asks first ("Screen only" is the default button).
- **Call view**: everyone has a tile (camera, or avatar), and each shared screen gets its own. Someone else's screen takes the spotlight automatically, with the rest in a strip below; clicking any video spotlights it, and "Show everyone" returns to the grid. Clicking an avatar, or right-clicking any tile, sets that person's volume.

**Next step:** a real call between two machines with camera and screen share, then Windows; then Phase 6.

### Phase 4 (merged to `main` in #19)

Voice channels are written and tested: 69 backend tests and 60 client tests. Against the Compose stack, LiveKit accepted the backend's tokens and rejected a forged one, and a real participant (LiveKit's CLI) joining and leaving showed up in, then left, the roster through signed webhooks. The desktop app builds and starts with WebRTC on NixOS. Two people talking through the app, and Windows, are untried.

**API additions** (token required; 404 for non-members)

| Method & path | Does |
|---|---|
| `POST /api/v1/channels/{id}/voice` | `{url, token, room}` to join a voice channel's call. Text channels: 400 `{"channel": ...}`. No LiveKit secret configured: 503 `{"voice": ...}` |
| `GET /api/v1/servers/{id}/voice` | `{ "channels": { channelId: [userId, ...] } }`, non-empty voice channels only |
| `POST /api/v1/livekit/webhook` | **Public**, for LiveKit only. 401 unless signed (see below) |

New server-topic event: `voice.changed` `{serverId, channelId, participants: [userId, ...]}` (the full list, empty when the last person leaves).

**Decisions**

- **A voice channel is a LiveKit room named by the channel id; the identity is the user id**, and the token's `name` is the display name. Tokens last 10 minutes (`LIVEKIT_TOKEN_TTL`), which only limits joining; a call in progress isn't cut. Grants: join that room, subscribe, publish the microphone only (screen share is Phase 5).
- **The backend learns who is in a call only from LiveKit's webhooks**, never from the client, so nobody can fake being in a channel. A webhook's `Authorization` is a JWT signed with the API secret, issued by the API key, whose `sha256` claim is the base64 SHA-256 of the exact body. Handled: `participant_joined`, `participant_left`, `room_finished`.
- **Rosters live in Redis** (`voice:{channelId}`: user id → participant sid). A "left" only removes the user if the sid still matches, because rejoining from another device replaces the old participant and its "left" can arrive after the new "joined".
- **One call at a time**, across servers. Joining another channel leaves the current one. Logging out, or leaving or losing the server, ends the call.
- **Client**: `VoiceEngine` hides LiveKit (as `Realtime` hides STOMP), and tests use `FakeVoiceEngine`. Per-person volume is local only (`flutter_webrtc` `Helper.setVolume`, 0–200%) and is re-applied when that person's track is (re)subscribed. Echo cancellation, noise suppression and auto gain are on.
- **Voice is optional**: with an empty `LIVEKIT_API_SECRET` the backend starts, and joining returns 503.
- **Least privilege**: join tokens can't send data messages or publish anything but the microphone; webhooks without an expiry are refused. Postgres and Redis are published on `127.0.0.1` only (Redis has no password), and the backend container runs as a non-root user.

**Next step:** a real two-person call in the GUI (two machines, or one plus `lk room join` from `RUNNING.md`), then Windows; then a LiveKit Cloud project for internet use.

### Phase 3 (merged to `main` in #19)

Real-time text is written and tested: 65 backend tests and 54 client tests. The app's own STOMP client was also run end to end against the Compose stack, with Redis: connect, presence on and off, typing, and a live message all arrived. It has not been tried by hand in the GUI or on Windows.

**API additions** (all need a token; the same 404-for-non-members rule)

| Method & path | Does |
|---|---|
| `GET /api/v1/channels/{id}/messages?before=&limit=` | History, **oldest first**. Newest `limit` (default 50, max 100), or the `limit` just older than message `before` |
| `POST /api/v1/channels/{id}/messages` `{content}` | Send (201). 1–4000 chars, trimmed. Voice channels: 400 `{"channel": ...}` |
| `PATCH /api/v1/messages/{id}` `{content}` | Edit, author only (403 otherwise); sets `editedAt` |
| `DELETE /api/v1/messages/{id}` | Author, owner or admin (204) |
| `GET /api/v1/servers/{id}/presence` | `{ "online": [userId, ...] }` among the members |

Message JSON: `{ id, channelId, author: { id, username, displayName }, content, createdAt, editedAt }`.

**Realtime protocol.** STOMP over a plain WebSocket at `/ws` (no SockJS). The CONNECT frame carries `Authorization: Bearer <jwt>`; a missing or bad token gets an ERROR frame. Heartbeats are 10s each way.

| Destination | Events (`{ "type", "data" }`) |
|---|---|
| `SUBSCRIBE /topic/channels/{id}` | `message.created` / `message.updated` (message JSON), `message.deleted` `{id, channelId}`, `typing` `{channelId, userId, username, displayName}` |
| `SUBSCRIBE /topic/servers/{id}` | `presence` `{userId, online}`, `channels.changed`, `members.changed`, `server.updated`, `server.deleted` (all `{serverId}`; clients refetch) |
| `SEND /app/channels/{id}/typing` | Empty body. At most one event per user and channel every 3s (Redis key); clients show it ~7s |

Only members may subscribe; anything else is refused. A SUBSCRIBE with a `receipt` header gets a RECEIPT once the broker has registered it (`SubscribeReceipts`; Spring's simple broker doesn't do this itself).

**Decisions**

- **Writes go over REST, reads arrive over STOMP.** The sender gets a normal response or field errors; everyone (sender included) gets the event. Events are published with `@TransactionalEventListener`, so rolled-back changes are never announced.
- **Every event goes through Redis pub/sub** (`doriuss:realtime`) and each instance forwards it to its own sockets. That makes several backend instances work with the in-memory broker.
- **Presence**: a user's sessions are a Redis set of `instanceId:sessionId`. Instances heartbeat every 10s into `presence:instances`; a sweep every 15s clears sessions of instances silent for 30s. A clean shutdown clears its own at once.
- **Realtime lives in its own package** and depends on servers/channels/messages, never the other way round: features publish Spring events (`MessageEvent`, `ServerChangedEvent`). Hence presence is its own endpoint rather than a field on members.
- **Client**: `Realtime` hides STOMP. Topic streams are shared and re-subscribed after reconnects. Sends are optimistic (`SendState.sending/failed`, retry or discard); a message's own event can beat its POST response, and the placeholder is matched and dropped. On every (re)connect the newest page is refetched and merged.

Still untried by hand in the GUI with two accounts, and on Windows.

### Phase 2 (merged to `main` in #19)

The backend and client for servers, channels and membership are written and tested: 45 backend tests and 40 client tests. The app has been launched on Linux against the live Compose backend. It has not been run on Windows or merged yet.

**API** (all need a token; non-members get **404**, so server ids can't be probed; members get **403** on owner/admin actions)

| Method & path | Does |
|---|---|
| `GET /api/v1/servers` | Servers I belong to, in join order |
| `POST /api/v1/servers` `{name}` | Create (201). Caller becomes OWNER; `#general` (text) and `General` (voice) are added |
| `GET`/`PATCH`/`DELETE /api/v1/servers/{id}` | Get / rename (owner, admin) / delete (owner only; channels and memberships cascade) |
| `GET /api/v1/servers/{id}/members` | Members with role; no emails |
| `DELETE /api/v1/servers/{id}/members/me` | Leave (204). The owner gets 409 |
| `POST /api/v1/servers/{id}/invite` | New invite code; the old one stops working (owner, admin) |
| `POST /api/v1/invites/{code}` | Join by invite. Idempotent; unknown code is 404 `{"invite": "not found"}` |
| `GET`/`POST /api/v1/servers/{id}/channels` `{name, type}` | List in position order / create at the end (owner, admin) |
| `PATCH`/`DELETE /api/v1/channels/{id}` `{name}` | Rename / delete (owner, admin) |

Text channel names are slugged by the server (`"Off Topic"` → `off-topic`); voice names are kept as typed. Invite codes are 8 random characters with look-alikes (0/O, 1/l/I) left out.

**Client:** a Discord-style shell (`/home`, `/servers/:id`, `/servers/:id/channels/:channelId`). The server rail and channel sidebar are always visible, and the member list shows when the window is at least 1100 px wide. Below 700 px the rail and sidebar move into a drawer. Dialogs cover create/join server, create/rename/delete channel, rename/delete/leave server, and invite (copy, reset). Channel panes are placeholders until messaging (Phase 3) and voice (Phase 4).

**Next step:** run it on Windows, then merge Phases 1 and 2. After that comes Phase 3 (real-time text).

### Phase 1

**Phase 1 is code-complete: backend B1–B11 and client F1–F8.** The backend passes the integration checkpoint. The checkpoint is automated (`AuthControllerTest.backendCheckpointFlow`, plus an expired-token 401 test) and was rerun by hand against Compose on 2026-12-08. The Phase 1 suite had 26 tests and runs against Postgres in Testcontainers, so Docker must be running.

| Task | Status | Notes |
|---|---|---|
| B1–B6 | Done | |
| B7 Register | Done | 201 / 400 field errors / 409 taken (username and email compared lowercased) |
| B8 JWT | Done | `JwtService`; secret from `JWT_SECRET` (≥ 32 bytes, app refuses to start otherwise) |
| B9 Login | Done | `AuthenticationManager` + `DaoAuthenticationProvider`; returns `{ token, id, username, displayName, email }` |
| B10 Filter chain | Done | `/api/v1/auth/**` public, everything else 401 without a token; CORS from `app.cors.allowed-origins` |
| B11 JWT filter | Done | Invalid/stale tokens fall through to the 401 entry point rather than erroring |
| Extra | Done | `GET /api/v1/users/me` so the client can validate a stored token at startup |
| F1 Dependencies | Done | Windows build needs the **C++ ATL** component of VS Build Tools (for `flutter_secure_storage`) |
| F2–F4 Models, repository, view model | Done | `ApiClient` reads the token from `TokenStorage` (not `AuthRepository`) to avoid a dependency cycle |
| F5–F6 Screens | Done | Register logs straight in afterwards; server field errors show under the field |
| F7 ApiClient | Done | A 401 on a request that carried a token clears it and emits on `unauthorized`, which signs the user out |
| F8 Route guard | Done | `AuthLoading` never redirects, so there's no login flash at startup |

The client has 25 tests (`flutter test`). Its data layer was also run once against the live Compose backend. **Not yet run on Windows.**

Validation rules are mirrored in `client/lib/auth/auth_validators.dart` and `RegisterRequest.java`; change both together.

## Known issues

1. ~~ADMIN can't be assigned.~~ Fixed in Phase 6: the owner assigns it, and the client reads roles from the member list.
2. **Channels can't be reordered.** `position` is set on create only; there is no move endpoint.
3. ~~Subscriptions outlive membership.~~ Fixed in Phase 6 for leaving and removal. A **deleted server's** subscriptions still linger until reconnect, but nothing is published on them any more.
4. **Port 8000 may be in use locally** by other dev tools. Compose binds `${APP_PORT:-8000}:8000`, so `APP_PORT=8080` moves it.
5. **Linux desktop builds need `libsecret`** (for `flutter_secure_storage`) **and `libgbm`, `libdrm` and PulseAudio** (for WebRTC); on NixOS use `client/shell.nix`. See "Running it".
6. **Catch-up covers the newest page only.** After a reconnect, edits and deletes in older loaded pages made meanwhile aren't seen until the channel is reopened.
7. **Typing names are a snapshot** of the display name at CONNECT.
8. **No unread state or notifications yet**; switching channels refetches history (providers are autoDispose).
9. ~~Nobody can be removed from a call.~~ Fixed in Phase 6: leaving or being removed takes you out of the server's calls, and deleting a voice channel ends its call, through LiveKit's server API (best effort: if that call fails, the replaced key still leaves them hearing only ciphertext).
10. **Rosters trust webhook delivery.** If the backend is down when LiveKit sends one, the roster stays wrong until that channel's next change or until its room closes. Nothing reconciles them against LiveKit yet.
11. **Local LiveKit only works on this machine** unless `LIVEKIT_NODE_IP` and `LIVEKIT_URL` are set to a LAN address (see `RUNNING.md`); over the internet it needs LiveKit Cloud or Phase 7's TURN.
12. ~~No rate limiting, no HTTPS.~~ Fixed in Phase 6 (rate limits; Caddy in `deploy/`). Development is still plain HTTP/WS on your machine.
13. **Sharing computer audio on Linux echoes the call.** libwebrtc records the PulseAudio monitor of the default output, which includes the call itself. The app asks before including it; per-app capture would need PipeWire routing.
14. **Call keys are readable by whoever runs the backend** (they're stored in Postgres in plain form, by design: see the E2EE design above). They protect calls from the media provider and the network, not from the server's operator. Call metadata (who, when, which channel) isn't encrypted.
15. **Participants joined with `lk room join` can't decrypt** calls now, since they have no key; they still show up in the roster.
16. **Minor:** some `pom.xml` entries pin versions the parent already manages; `.idea/` files are tracked.
17. **The per-account login limit can be used to annoy.** 20 failed logins in 15 minutes to one address, from anywhere, blocks that account's logins until the window ends. Acceptable for a group of friends; a lockout that only counts failures from unfamiliar devices would be better.
18. **Removing someone doesn't stop them rejoining** with the invite code they already have. Reset the code too; there are no bans yet.
19. **The device list's IP in development** is Docker's gateway (e.g. `172.18.0.1`), since nothing forwards the real one. In production Caddy does.
20. **Phase 6 is untried on a real VPS** with a domain, LiveKit Cloud and a real mail provider; `DEPLOY.md` is written from the parts tested locally.

Resolved since the last snapshot: lists aren't live (server, channel and member changes now arrive as events). Earlier: `display_name` nullable in the database (V3), and the app hanging on the loading screen at startup (the binding wasn't initialised before the token read). Before that: missing migrations, the `Message` UUID/IDENTITY mapping (entity removed until Phase 3), the Compose database name, hard-coded credentials (now in `.env`), package-by-layer for auth, `BackendApplicationTests` needing a manual database, and the client's narrow ping error handling.

## Conventions

**Backend**
- API routes live under `/api/v1/`.
- Entities are regular classes with Lombok; response shapes and DTOs are records (as in `PingResponse`).
- Primary keys are UUIDs; tables have `created_at` and `updated_at` as `TIMESTAMPTZ`.
- The password field is always `passwordHash`, and it never appears in a response.
- **Flyway owns the schema** (`V{n}__{description}.sql` in `src/main/resources/db/migration/`). Hibernate only validates it.
- Errors use one JSON shape from a `@RestControllerAdvice`, e.g. `{ "errors": { "email": "must not be blank" } }`. Throw `ApiException.notFound/forbidden/conflict` for 404/403/409.
- Resources a caller may not see return 404, not 403 (`ServerAccess.requireMember`). 403 is for members who lack the role.
- Cross-feature side effects go through events (e.g. `ServerCreatedEvent` → default channels), so features don't import each other's services.
- Services are `@Transactional` and build DTOs inside the transaction; `open-in-view` is off.
- API tests extend `support/ApiIntegrationTest` (one shared Postgres container, `tokenFor(username)` which starts a real session, `call(...)`). Rate limits are off in the `test` profile.
- Anything guessable or floodable gets a limit: per IP in `RateLimitFilter`'s rules, per account with `RateLimiter.check(...)` in the service.
- Secrets that are looked up (refresh tokens, reset codes) are stored only as SHA-256 hashes (`RefreshTokens.hash`).
- Login failures return 401 for both unknown email and wrong password, to prevent account enumeration.
- Secrets come from environment variables.

**Client**
- Riverpod: each feature exposes a `Provider` for its repository and a `Notifier`/`AsyncNotifier` for its state. Widgets are `ConsumerWidget`s and never call a repository directly.
- Notifier mutations update state in place and rethrow `AppException`s. The calling dialog shows `describeError(e)` inline.
- Hand-written `fromJson`/`toJson` on regular classes, following `ping.dart`; no code generation yet.
- Feature repositories take an `ApiClient` and throw typed exceptions.
- Tests use `testContainer(FakeBackend, TokenStorage)`, signed in with `InMemoryTokenStorage(backend.sessionFor(email))`; new endpoints need a handler in `test/fake_backend.dart`.
- Public endpoints (login, register, password reset) pass `auth: false` to `ApiClient.post`, so no token is sent or renewed.
- **Look and feel** (iOS-style, minimal) lives in `lib/core/theme.dart` and `lib/core/brand.dart`. `Palette` has neutral system greys in light and dark: `deep` (sidebars, grouped lists), `page` (white or black), `card`, `raised`, `fill` (fields, composer), three text roles, and one ember tint. Take colours from `Palette.of(context)`, never hard-coded values. Ember is used sparingly: primary buttons, the send button, tinted action rows, the cursor and the Home mark. Corners use `continuous(radius)` (superellipse). Radius constants run key 6, row 8, control 10, tile 12, card 16, dialog 18. Motion is `kEase`/`kFast`. `brand.dart` holds `Wordmark`, `BrandMark`, `Avatar` (squircle for servers, circle for people), `Keycaps`, `InvitePass` (the one rich object: a flat pass in the server's `identityColor`), `SectionLabel`, `GroupedList`/`GroupedRow` (iOS inset grouped lists) and `StatusDot`. Invite codes are always shown as `Keycaps`. Fonts are bundled in `assets/fonts`: Inter 400/500/600 for everything, with `kTabular` figures for times and counts, and JetBrains Mono only for invite codes (all SIL OFL). Icons are Lucide (`lucide_icons_flutter`), 16–18px in the text's colour. Copy is sentence case, with no exclamation marks and no greetings.

## Running it

Step-by-step Linux setup, with troubleshooting, is in `RUNNING.md`. Run from the repo root unless noted. Copy `.env.example` to `.env` and fill in every value, including `JWT_SECRET` (e.g. `openssl rand -base64 48`) and, for voice, `LIVEKIT_API_SECRET` (`openssl rand -hex 32`).

```sh
docker compose up --build        # backend + Postgres + Redis + LiveKit

docker compose up db redis       # Postgres (host :5433) and Redis (host :6380) only
cd backend && ./mvnw spring-boot:run   # needs SPRING_DATASOURCE_*, JWT_SECRET, REDIS_PORT=6380

cd backend && ./mvnw test        # needs Docker (Testcontainers)
cd client && flutter run -d windows   # add --dart-define=API_BASE_URL=http://host:port to change the backend

# Linux (NixOS): flutter isn't on PATH, and the build needs libsecret and WebRTC's libraries
cd client && nix-shell --run 'flutter run -d linux'
cd client && flutter test
```

The backend listens on `:8000` (set `APP_PORT` to use another host port, e.g. `APP_PORT=8080 docker compose up`), and Postgres on `:5433` on the host.

**Phase 1 backend checkpoint** (run before any Flutter auth work):

1. `POST /api/v1/auth/register` → 201, with no `passwordHash` in the response
2. `POST /api/v1/auth/login` → 200, with a `token`
3. `GET /api/v1/ping` with `Authorization: Bearer <token>` → 200
4. `GET /api/v1/ping` without the header → 401

## Roadmap

| Phase | Focus | Status |
|---|---|---|
| 0 | Foundations: ping endpoint + Flutter screen | Done |
| 1 | Auth & accounts | Done (not yet run on Windows) |
| 2 | Servers, channels, membership; Riverpod | Code-complete, not yet run on Windows |
| 3 | Real-time text (WebSocket/STOMP, Redis presence) | Code-complete, end-to-end tested; GUI and Windows runs pending |
| 4 | Voice (LiveKit) | Merged; a two-person call, Windows and LiveKit Cloud pending |
| 5 | Screen share & video, with E2EE calls | Merged (#21); a real video call and Windows pending |
| 6 | Harden & deploy (VPS + LiveKit Cloud, Caddy, rate limits, revocable sessions, password reset) + admin roles | **In progress**: code-complete and tested; a real VPS deployment pending |
| 7 | Self-host LiveKit + TURN *(optional)* | |
| 8 | Mobile (iOS + Android) | |
| 9+ | Roles, reactions, threads, uploads, push, search | |
