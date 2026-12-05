# Doriuss — Project Context

Orientation for anyone (human or AI) picking up this repo: what it is, where it stands, and what doesn't match the plan.

*Snapshot: 2026-12-05, on branch `feat/phase1-auth`. Update "Current state" and "Known issues" as work lands.*

**Where to look for what**

| Document | Use it for |
|---|---|
| `README.md` | Public summary of the project |
| `IMPLEMENTATION_PLAN.md` | Full roadmap, domain model, architecture principles |
| `PHASE_1_TASKS.md` | Task-by-task breakdown of the current phase (B1–B11, F1–F8) |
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
| Data | PostgreSQL 17 (Compose), Spring Data JPA, Flyway dependencies | Redis |
| Auth | Spring Security 7, BCrypt, JJWT 0.13.0 (HS256, 7-day tokens), JWT filter | Refresh tokens (Phase 6) |
| Other backend | Validation starter, Lombok, devtools; Testcontainers for tests | WebSocket + STOMP, LiveKit server SDK |
| Client | Flutter, Dart `^3.12.2`, `http` | `flutter_secure_storage`, `go_router`, `provider`, Riverpod, `stomp_dart_client`, `livekit_client` |
| Deploy | `backend/Dockerfile`, `docker-compose.yml` (app + db) | Redis service, Caddy, VPS |

**Decisions that override the older docs**

- **Spring Boot is 4.1.0**, not the 3.x stated in the README and plan. That means Spring Security 7 and Hibernate 7, so tutorials written for older versions may not apply. `WebSecurityConfigurerAdapter` is gone.
- **Client state is `ChangeNotifier` + `provider` for Phase 1**, with Riverpod introduced in Phase 2. The plan's Phase 1 says Riverpod; `PHASE_1_TASKS.md` supersedes it.
- **Refresh tokens are deferred to Phase 6.** Phase 1 uses a single 7-day HS256 access token.

## Repository layout

```
backend/                              Spring Boot app (io.github.cptfahd.backend)
  src/main/java/.../
    BackendApplication.java
    auth/                             User, UserRepository, AuthController (/register, /login),
                                      AuthService, JwtService, JwtAuthenticationFilter, AuthUser, dto/
    users/UserController.java         GET /api/v1/users/me
    common/                           GlobalExceptionHandler + ErrorResponse ({ "errors": {...} })
    config/SecurityConfig.java        filter chain, CORS, AuthenticationManager, BCrypt
    web/PingController.java           GET /api/v1/ping (authenticated)
  src/main/resources/application.properties
  src/main/resources/db/migration/    V1 users, V2 display_name
  Dockerfile
client/                               Flutter app, Windows target first
  lib/main.dart                       App entry and the whole ping screen (MVVM in one file)
  lib/ping.dart                       Ping model, the hand-written fromJson pattern to follow
docker-compose.yml                    app (:8000) + db (:5432)
```

## Current state

**Phase 1 backend is done (B1–B11) and passes the integration checkpoint.** All four checkpoint calls were run against the real Compose build on 2026-12-05. The suite has 26 tests and runs against Postgres in Testcontainers, so Docker must be running.

| Task | Status | Notes |
|---|---|---|
| B1–B6 | Done | |
| B7 Register | Done | 201 / 400 field errors / 409 taken (username and email compared lowercased) |
| B8 JWT | Done | `JwtService`; secret from `JWT_SECRET` (≥ 32 bytes, app refuses to start otherwise) |
| B9 Login | Done | `AuthenticationManager` + `DaoAuthenticationProvider`; returns `{ token, id, username, displayName, email }` |
| B10 Filter chain | Done | `/api/v1/auth/**` public, everything else 401 without a token; CORS from `app.cors.allowed-origins` |
| B11 JWT filter | Done | Invalid/stale tokens fall through to the 401 entry point rather than erroring |
| Extra | Done | `GET /api/v1/users/me` so the client can validate a stored token at startup |
| F1–F8 Flutter auth | Not started | |

**Next step:** F1 → F2 → F3 + F7 → F4 → F5 + F6 → F8. Mirror the server's username rule on the client: 3–32 characters, `^[A-Za-z0-9_.]+$`. Password: 8–72 characters.

## Known issues

1. **`display_name` is nullable in the database** (V2) but `nullable = false` on the entity. Registration always sets it; a V3 migration with `SET NOT NULL` would make them agree.
2. **Client error handling is narrow.** `ApiViewModel.pingApi` only catches `HttpException`, pings twice on startup, and hard-codes `localhost:8000`. The ping screen now gets a 401 until the client sends a token (F7).
3. **Port 8000 may be in use locally** by other dev tools. Compose binds `8000:8000`.
4. **Minor:** the Dockerfile's stage comments are swapped; some `pom.xml` entries pin versions the parent already manages; `.idea/` files are tracked.

Resolved since the last snapshot: missing migrations, the `Message` UUID/IDENTITY mapping (entity removed until Phase 3), the Compose database name, hard-coded credentials (now in `.env`), package-by-layer for auth, and `BackendApplicationTests` needing a manual database.

## Conventions

**Backend**
- API routes live under `/api/v1/`.
- Entities are regular classes with Lombok; response shapes and DTOs are records (as in `PingResponse`).
- Primary keys are UUIDs; tables have `created_at` and `updated_at` as `TIMESTAMPTZ`.
- The password field is always `passwordHash`, and it never appears in a response.
- **Flyway owns the schema** (`V{n}__{description}.sql` in `src/main/resources/db/migration/`). Hibernate only validates it.
- Errors use one JSON shape from a `@RestControllerAdvice`, e.g. `{ "errors": { "email": "must not be blank" } }`.
- Login failures return 401 for both unknown email and wrong password, to prevent account enumeration.
- Secrets come from environment variables.

**Client**
- MVVM: Model → `ChangeNotifier` ViewModel → View via `ListenableBuilder`.
- Hand-written `fromJson`/`toJson` on regular classes, following `ping.dart`; no code generation yet.
- Feature repositories take an `ApiClient` and throw typed exceptions, and ViewModels turn those into readable messages (from F3 and F7 onward).

## Running it

Run from the repo root unless noted. Copy `.env.example` to `.env` and fill in every value, including `JWT_SECRET` (e.g. `openssl rand -base64 48`).

```sh
docker compose up --build        # backend + Postgres

docker compose up db             # Postgres only
cd backend && ./mvnw spring-boot:run   # needs SPRING_DATASOURCE_* and JWT_SECRET set

cd backend && ./mvnw test        # needs Docker (Testcontainers)
cd client && flutter run -d windows
```

The backend listens on `:8000`, and Postgres on `:5432`.

**Phase 1 backend checkpoint** (run before any Flutter auth work):

1. `POST /api/v1/auth/register` → 201, with no `passwordHash` in the response
2. `POST /api/v1/auth/login` → 200, with a `token`
3. `GET /api/v1/ping` with `Authorization: Bearer <token>` → 200
4. `GET /api/v1/ping` without the header → 401

## Roadmap

| Phase | Focus | Status |
|---|---|---|
| 0 | Foundations: ping endpoint + Flutter screen | Done |
| 1 | Auth & accounts | **In progress** |
| 2 | Servers, channels, membership; Riverpod | |
| 3 | Real-time text (WebSocket/STOMP, Redis presence) | |
| 4 | Voice (LiveKit Cloud) | |
| 5 | Screen share & video | |
| 6 | Harden & deploy (VPS, Caddy, secrets, refresh tokens) | |
| 7 | Self-host LiveKit + TURN *(optional)* | |
| 8 | Mobile (iOS + Android) | |
| 9+ | Roles, reactions, threads, uploads, push, search | |
