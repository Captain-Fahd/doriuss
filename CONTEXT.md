# Doriuss — Project Context

Orientation for anyone (human or AI) picking up this repo: what it is, where it stands, and what doesn't match the plan.

*Snapshot: 2026-12-10, on branch `feat/phase5-video`, from `main` (which has Phases 1–4, merged in #19). Update "Current state" and "Known issues" as work lands.*

**Where to look for what**

| Document | Use it for |
|---|---|
| `README.md` | Public summary of the project |
| `IMPLEMENTATION_PLAN.md` | Full roadmap, domain model, architecture principles |
| `PHASE_1_TASKS.md` | Task-by-task breakdown of the current phase (B1–B11, F1–F8) |
| `RUNNING.md` | How to run it on Linux |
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
| Auth | Spring Security 7, BCrypt, JJWT 0.13.0 (HS256, 7-day tokens), JWT filter | Refresh tokens (Phase 6) |
| Other backend | Validation starter, Lombok, devtools, WebSocket + STOMP (simple broker); Testcontainers (Postgres, Redis) for tests | |
| Client | Flutter, Dart `^3.12.2`, `http`, `flutter_secure_storage`, `go_router`, `flutter_riverpod` 3.5, `stomp_dart_client` 3, `livekit_client` 2.15 (+ `flutter_webrtc` for per-track volume) | |
| Media | LiveKit server 1.13 in Compose for development (`livekit/livekit.yaml`) | LiveKit Cloud (needs a project), self-hosting with TURN (Phase 7) |
| Deploy | `backend/Dockerfile`, `docker-compose.yml` (app + db + redis + livekit) | Caddy, VPS |

**Decisions that override the older docs**

- **Spring Boot is 4.1.0**, not the 3.x stated in the README and plan. That means Spring Security 7 and Hibernate 7, so tutorials written for older versions may not apply. `WebSecurityConfigurerAdapter` is gone.
- **Client state is Riverpod 3 (`flutter_riverpod`, no code generation) since Phase 2.** Phase 1 used `ChangeNotifier` + `provider`; that was migrated and `provider` removed. Automatic retry of failed providers is turned off in `main.dart`, because the UI shows its own Retry.
- **Phase 2 is implemented by Claude at the owner's request**, unlike Phase 1's guide-only approach. There is no `PHASE_2_TASKS.md`; this file records the decisions.
- **No LiveKit server SDK.** Join tokens and webhook checks are plain HS256 JWTs, signed and verified with JJWT, which the backend already uses.
- **Refresh tokens are deferred to Phase 6.** Phase 1 uses a single 7-day HS256 access token.

## Repository layout

```
backend/                              Spring Boot app (io.github.cptfahd.backend)
  src/main/java/.../
    BackendApplication.java
    auth/                             User, UserRepository, AuthController (/register, /login),
                                      AuthService, JwtService, JwtAuthenticationFilter, AuthUser, dto/
    users/UserController.java         GET /api/v1/users/me
    servers/                          Server, Membership (MemberRole), ServerAccess (membership checks),
                                      ServerService, ServerController, InviteController, ServerCreatedEvent,
                                      ServerChangedEvent, dto/
    channels/                         Channel (ChannelType), ChannelService (+ default channels on
                                      ServerCreatedEvent), ChannelController, dto/
    messages/                         Message, MessageRepository (cursor paging), MessageService, MessageController,
                                      MessageEvent, dto/
    realtime/                         WebSocketConfig (/ws), StompAuthInterceptor, SubscribeReceipts, Topics,
                                      RealtimeBroadcaster → Redis → RedisRelay → STOMP, MessageEventRelay,
                                      ServerEventRelay, PresenceService/Controller, SessionEvents, TypingController
    voice/                            LiveKitProperties, LiveKitTokens (join tokens, webhook checks), VoiceRoster
                                      (Redis), VoiceService, VoiceController, LiveKitWebhookController
    common/                           GlobalExceptionHandler, ErrorResponse ({ "errors": {...} }),
                                      ApiException (404/403/409 in that shape)
    config/SecurityConfig.java        filter chain, CORS, AuthenticationManager, BCrypt
    web/PingController.java           GET /api/v1/ping (authenticated)
  src/main/resources/application.properties
  src/main/resources/db/migration/    V1 users, V2 display_name, V3 display_name NOT NULL,
                                      V4 servers + memberships + channels, V5 messages
  Dockerfile
  requests.http                       manual requests (IntelliJ HTTP Client): checkpoint, servers, channels, messages
client/                               Flutter app, Windows target first
  lib/main.dart                       ProviderContainer (retry off) → checkStoredAuth → DoriussApp
  lib/router.dart                     routerProvider: go_router routes and the authRedirect guard
  lib/core/                           ApiClient, typed exceptions, TokenStorage, API_BASE_URL,
                                      providers.dart (tokenStorage/apiClient), describeError(),
                                      theme.dart (Palette, buildTheme), brand.dart (shared visuals)
  lib/auth/                           models, AuthRepository, AuthNotifier + authProvider (sealed AuthState),
                                      login/register screens, validators
  lib/servers/                        models, ServerRepository, serversProvider (+ serverProvider,
                                      membersProvider, canManageServerProvider)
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
  lib/shell/                          AppShell layout, ServerRail, ChannelSidebar, MemberList, dialogs
  lib/home/                           HomePane + pingProvider
  lib/ping.dart                       Ping model, the hand-written fromJson pattern to follow
  test/                               unit + widget tests against an in-memory FakeBackend (which also
                                      publishes live events to a FakeRealtime); test_app.dart wires both
docker-compose.yml                    app (:8000, or $APP_PORT) + db (host :5433) + redis (host :6380)
                                      + livekit (:7880 ws, :7881 tcp, :7882 udp)
livekit/livekit.yaml                  local LiveKit config: ports and the webhook to the app (keys come from .env)
```

## Requirements (decided 2026-12-10)

- **Audience:** a few trusted friends (under ~20). Invite codes are enough; moderation stays light.
- **Hosting (Phase 6):** a rented VPS for the backend behind Caddy (HTTPS), and LiveKit Cloud for media.
- **Security features wanted:** revocable sessions (refresh tokens, "log out everywhere", device list), password reset by email, and end-to-end encrypted calls. Two-factor auth is not planned.
- **Order:** Phase 5 (screen share and video) next, with E2EE; then Phase 6 (hardening and deploy).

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

### Phase 5 (in progress on `feat/phase5-video`)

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
- **Rotation reaches calls in progress**: on `voice.key.rotated` the client fetches the new key and switches to its index. The person who left can't fetch it (404), so even while LiveKit keeps them connected (known issue 9) they only receive ciphertext.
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

1. **ADMIN can't be assigned yet.** The role exists and the backend honours it, but there's no endpoint to grant it. The client's `canManageServerProvider` therefore checks `ownerId`; switch it to the member's role when roles land.
2. **Channels can't be reordered.** `position` is set on create only; there is no move endpoint.
3. **Subscriptions outlive membership.** Someone who leaves (or whose server is deleted) keeps any topic subscription made while a member until they reconnect. Fine for now; kicking (Phase 9 roles) should close it.
4. **Port 8000 may be in use locally** by other dev tools. Compose binds `${APP_PORT:-8000}:8000`, so `APP_PORT=8080` moves it.
5. **Linux desktop builds need `libsecret`** (for `flutter_secure_storage`) **and `libgbm`, `libdrm` and PulseAudio** (for WebRTC); on NixOS use `client/shell.nix`. See "Running it".
6. **Catch-up covers the newest page only.** After a reconnect, edits and deletes in older loaded pages made meanwhile aren't seen until the channel is reopened.
7. **Typing names are a snapshot** of the display name at CONNECT.
8. **No unread state or notifications yet**; switching channels refetches history (providers are autoDispose).
9. **Nobody can be removed from a call.** Leaving or losing a server ends your own call on that device, but the backend can't disconnect anyone from LiveKit (that needs LiveKit's server API), so a call on another device carries on until it ends. Deleting a voice channel doesn't end the call in it either.
10. **Rosters trust webhook delivery.** If the backend is down when LiveKit sends one, the roster stays wrong until that channel's next change or until its room closes. Nothing reconciles them against LiveKit yet.
11. **Local LiveKit only works on this machine** unless `LIVEKIT_NODE_IP` and `LIVEKIT_URL` are set to a LAN address (see `RUNNING.md`); over the internet it needs LiveKit Cloud or Phase 7's TURN.
12. **No rate limiting** on login, register, invite codes or the webhook, so passwords and codes can be guessed as fast as the server answers. Planned for Phase 6, with HTTPS (everything is plain HTTP/WS in development, so tokens cross the network unencrypted).
13. **Sharing computer audio on Linux echoes the call.** libwebrtc records the PulseAudio monitor of the default output, which includes the call itself. The app asks before including it; per-app capture would need PipeWire routing.
14. **Call keys are readable by whoever runs the backend** (they're stored in Postgres in plain form, by design: see the E2EE design above). They protect calls from the media provider and the network, not from the server's operator. Call metadata (who, when, which channel) isn't encrypted.
15. **Participants joined with `lk room join` can't decrypt** calls now, since they have no key; they still show up in the roster.
16. **Minor:** some `pom.xml` entries pin versions the parent already manages; `.idea/` files are tracked.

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
- API tests extend `support/ApiIntegrationTest` (one shared Postgres container, `tokenFor(username)`, `call(...)`).
- Login failures return 401 for both unknown email and wrong password, to prevent account enumeration.
- Secrets come from environment variables.

**Client**
- Riverpod: each feature exposes a `Provider` for its repository and a `Notifier`/`AsyncNotifier` for its state. Widgets are `ConsumerWidget`s and never call a repository directly.
- Notifier mutations update state in place and rethrow `AppException`s. The calling dialog shows `describeError(e)` inline.
- Hand-written `fromJson`/`toJson` on regular classes, following `ping.dart`; no code generation yet.
- Feature repositories take an `ApiClient` and throw typed exceptions.
- Tests use `testContainer(FakeBackend, TokenStorage)`; new endpoints need a handler in `test/fake_backend.dart`.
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
| 5 | Screen share & video, with E2EE calls | **In progress**: code-complete and tested; a real video call and Windows pending |
| 6 | Harden & deploy (VPS + LiveKit Cloud, Caddy, rate limits, revocable sessions, password reset) | |
| 7 | Self-host LiveKit + TURN *(optional)* | |
| 8 | Mobile (iOS + Android) | |
| 9+ | Roles, reactions, threads, uploads, push, search | |
