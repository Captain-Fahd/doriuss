# Running Doriuss on Linux

For putting it on the internet for friends, see `DEPLOY.md`. This guide is for development on your own machine.

This starts the backend (Spring Boot, PostgreSQL, Redis, a local LiveKit media server for voice, and Mailpit to catch emails) in Docker and runs the Flutter desktop client against it. Run commands from the repo root unless a step says otherwise.

## 1. Prerequisites

| Tool | Why | Check |
|---|---|---|
| Docker with the Compose plugin | Runs the backend and database | `docker compose version` |
| Flutter SDK (Dart ≥ 3.12) | Builds the client | `flutter --version` |
| Linux desktop build deps | Flutter's Linux toolchain | `flutter doctor` |
| `libsecret` (with dev headers) | `flutter_secure_storage` keeps the login token in the system keyring | `pkg-config --modversion libsecret-1` |
| `libgbm`, `libdrm`, PulseAudio dev headers | WebRTC (voice) links against them | `pkg-config --modversion gbm libdrm libpulse` |

You don't need Java or Maven to *run* the app, because the backend is built inside Docker. You need JDK 21 only to run the backend outside Docker or to run its tests.

**Debian / Ubuntu**

```sh
sudo apt install clang cmake ninja-build pkg-config libgtk-3-dev libsecret-1-dev libgbm-dev libdrm-dev libpulse-dev
```

**Fedora**

```sh
sudo dnf install clang cmake ninja-build pkgconf-pkg-config gtk3-devel libsecret-devel mesa-libgbm-devel libdrm-devel pulseaudio-libs-devel
```

**Arch**

```sh
sudo pacman -S clang cmake ninja pkgconf gtk3 libsecret mesa libdrm libpulse
```

**NixOS:** `client/shell.nix` has Flutter, every library the build and the app need, and the linker and library paths WebRTC wants. Run the client steps below inside it:

```sh
cd client
nix-shell        # flakes-only systems: nix-shell -I nixpkgs=flake:nixpkgs
```

A keyring service (GNOME Keyring or KWallet) must be running in your desktop session. Without one, the client can't save the login.

## 2. Configure the backend

```sh
cp .env.example .env
```

Fill in every value in `.env`:

```sh
POSTGRES_DB=doriuss
POSTGRES_USER=doriuss
POSTGRES_PASSWORD=<any password>
JWT_SECRET=<paste the output of: openssl rand -base64 48>
LIVEKIT_API_KEY=devkey
LIVEKIT_API_SECRET=<paste the output of: openssl rand -hex 32>
```

`JWT_SECRET` must be at least 32 bytes, or the backend refuses to start. `LIVEKIT_API_SECRET` must be too; leave it empty to run without voice (joining a voice channel then says voice isn't set up). Leave `LIVEKIT_URL` unset for the local media server. To use LiveKit Cloud instead, set `LIVEKIT_URL` (`wss://<project>.livekit.cloud`), `LIVEKIT_API_KEY` and `LIVEKIT_API_SECRET` to your project's values, and in the Cloud dashboard add a webhook to `https://<your backend>/api/v1/livekit/webhook` (it must be reachable from the internet).

## 3. Start the backend

```sh
docker compose up --build -d
```

The first build takes a few minutes. This starts:

- the API on **http://localhost:8000**
- PostgreSQL on **localhost:5433** (the host port; inside Compose it's 5432)
- Redis on **localhost:6380** (presence, typing, who's in voice, and passing live events between backend instances)
- Mailpit's inbox on **http://localhost:8025**: password reset emails land here, and nothing is really sent
- LiveKit on **localhost:7880** (WebSocket), **7881/tcp** and **7882/udp** (media). The client talks to it directly; LiveKit tells the backend who joined and left through webhooks to `http://app:8000`, so voice rosters only work when the backend runs in Compose too

Live updates use a WebSocket at `/ws` on the same port as the API.

**If port 8000 is already taken** (other dev tools often use it), pick another host port:

```sh
APP_PORT=8080 docker compose up --build -d
```

Check that it's up. An unauthenticated ping should return **401**:

```sh
curl -i http://localhost:8000/api/v1/ping      # or :8080
```

Logs: `docker compose logs -f app`

## 4. Run the client

```sh
cd client
flutter pub get
flutter run -d linux
```

If the backend isn't on `localhost:8000`, tell the client where it is:

```sh
flutter run -d linux --dart-define=API_BASE_URL=http://localhost:8080
```

`API_BASE_URL` is a compile-time value. Pass it again whenever you rebuild.

**A build you can launch without `flutter run`:**

```sh
flutter build linux --release --dart-define=API_BASE_URL=http://localhost:8080
./build/linux/x64/release/bundle/client
```

On NixOS, launch the bundle from inside `nix-shell` so it can find `libsecret` and WebRTC's libraries at run time.

## 5. Try it

1. Register an account. You're signed in straight away.
2. Choose **Create a server** on Home (or **Add a server**, the + in the left rail). It comes with `#general` and a `General` voice channel.
3. In the server menu next to the server's name, choose **Invite people** to get a code. Another account can join with **Join with a code**.
4. Type in `#general` and press **Enter** to send (**Shift+Enter** for a new line). Hover a message to edit or delete it.
5. Open the `General` voice channel and choose **Join voice**. The bar above your name keeps **Mute** and **Leave voice** on every screen. In a call, click someone's tile to change how loud they are for you.
6. In a call, the camera button turns your camera on and the screen button shares a window or a screen. On Wayland your desktop asks what to share; elsewhere Doriuss shows a picker. Someone else's shared screen fills the view; click any video to make it big, or **Show everyone** for the grid. Calls are end-to-end encrypted: LiveKit only relays sound and video it can't read.

7. **Account** (the gear next to your name) lists your signed-in devices; sign out any of them, or all but this one, and change your password there (that signs out your other devices too).
8. Logged out and forgot the password? **Forgot password?** on the login screen emails a code. In development, read it at http://localhost:8025.
9. In the member list (or **Members** in the server menu), the owner can make someone an admin, hand the server over, or remove someone; admins can remove plain members. Someone removed sees a notice and drops out of the server, and out of any call in it.

You stay signed in for 30 days after you last used the app. The access token it sends lasts 15 minutes and renews itself, so a device you sign out elsewhere is cut off within moments.

To see messages, typing and online dots arrive live, you need a second account somewhere else. Two copies of the client on the same machine share one keyring entry, so they end up signed in as the same person. Either run the second client on another computer (with `--dart-define=API_BASE_URL=http://<this machine's IP>:8000`), or act as the second user from `backend/requests.http` or `curl`. Messages sent that way appear in the open client straight away.

Voice from another computer needs LiveKit to advertise an address it can reach: in `.env` set `LIVEKIT_NODE_IP=<this machine's LAN IP>` and `LIVEKIT_URL=ws://<that IP>:7880`, then `docker compose up -d`.

For voice, a second person can also join from LiveKit's CLI, with a user id as identity and a voice channel id as room (both from the API). `lk` reads the key and secret from the environment, so load them from `.env` rather than typing the secret, which would leave it in your shell history:

```sh
set -a; . ./.env; set +a     # exports LIVEKIT_API_KEY and LIVEKIT_API_SECRET for this shell
nix shell nixpkgs#livekit-cli --command lk room join --url ws://localhost:7880 --identity <user id> <channel id>
```

They appear in the call and under the channel in the sidebar. Calls are end-to-end encrypted and `lk` has no key, so you won't hear each other; this checks joining and the roster, not audio.

## Stopping and resetting

```sh
docker compose down          # stop; data is kept
docker compose down -v       # stop and delete the database volume (Redis keeps nothing on disk)
```

## Tests

```sh
cd backend && ./mvnw test    # JDK 21; Docker must be running (Testcontainers)
cd client && flutter test
```

## Troubleshooting

| Symptom | Cause / fix |
|---|---|
| `Bind for 0.0.0.0:8000 failed: port is already allocated` | Something else uses port 8000. Start with `APP_PORT=8080` and run the client with `--dart-define=API_BASE_URL=http://localhost:8080`. |
| `JWT_SECRET` error when Compose starts | `.env` is missing the secret, or it is shorter than 32 bytes. |
| Linux build fails with `libsecret-1` not found | Install the libsecret dev package (on NixOS, build inside `client/shell.nix`). |
| Linux build fails linking `libwebrtc.so` (`libgbm.so.1` or `libdrm.so.2` not found) | Install the gbm and drm dev packages. On NixOS, build inside `client/shell.nix`, and delete `client/build/linux` once so CMake picks up its flags. |
| `flutter: command not found` on NixOS | Use `nix-shell` in `client/` (step 1). |
| Client shows a connection error on login | The backend isn't up, or `API_BASE_URL` points at the wrong port. Check with `curl` (step 3). |
| Login works but isn't remembered after restart | No keyring service is running in your session. |
| "Live updates paused, reconnecting" stays up | The WebSocket can't reach `/ws`: the backend is down or restarting, or `API_BASE_URL` is wrong. It retries every few seconds. |
| Backend run with `./mvnw spring-boot:run` fails on Redis | Start it with `docker compose up -d db redis` and set `REDIS_PORT=6380`. |
| "Too many attempts" / HTTP 429 | Rate limits (e.g. 10 logins a minute per address). Wait for the time in `Retry-After`. In development you can turn them off with `RATE_LIMIT_ENABLED=false` in `.env`. |
| Signed out with "You were signed out" | Your session ended: signed out from another device, a password change or reset, or 30 days unused. Log in again. |
| Password reset says the server can't send email | `MAIL_HOST` is empty. Compose sets it to Mailpit; for the backend outside Compose, set `MAIL_HOST=localhost MAIL_PORT=1025 MAIL_SMTP_AUTH=false MAIL_STARTTLS=false` and publish Mailpit's port 1025. |
| Everyone signed out after an update | Sessions changed in Phase 6: tokens from older versions aren't accepted. Log in once again. |
| "Couldn't join voice. Voice isn't set up on this server" | `LIVEKIT_API_SECRET` is empty in `.env`. Set it (32+ bytes) and `docker compose up -d`. |
| Joining voice spins, then fails | The client can't reach LiveKit at `LIVEKIT_URL` (default `ws://localhost:7880`), or UDP 7882 and TCP 7881 are blocked. `curl localhost:7880` should answer `OK`. |
| Screen share does nothing, or fails, on Linux (Wayland) | Sharing goes through the desktop portal and PipeWire. `xdg-desktop-portal` plus your desktop's backend (`-gnome`, `-kde` or `-wlr`) must be running, and PipeWire on the library path (on NixOS, run inside `client/shell.nix`). |
| Shared screen has no sound on Linux | Doriuss asks first on Linux; choose **Include audio**. Audio needs the PulseAudio dev package at build time (`libpulse`; delete `client/build/linux` after installing it). |
| Others hear themselves when you share audio on Linux | Expected: Linux records everything your computer plays, the call included. Share the screen alone, or have everyone mute while you watch something. |
| A tile shows an open lock | That person's sound or video can't be decrypted: one of you has an outdated call key, usually right after someone left the server. Leaving and rejoining the call fetches the current key. |
| In a call, but the sidebar doesn't list who's in it | LiveKit's webhooks aren't reaching the backend. They go to `http://app:8000` inside Compose, so the backend must run in Compose. `docker compose logs livekit` shows failed deliveries. |
