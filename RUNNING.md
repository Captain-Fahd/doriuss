# Running Doriuss on Linux

This starts the backend (Spring Boot, PostgreSQL and Redis) in Docker and runs the Flutter desktop client against it. Run commands from the repo root unless a step says otherwise.

## 1. Prerequisites

| Tool | Why | Check |
|---|---|---|
| Docker with the Compose plugin | Runs the backend and database | `docker compose version` |
| Flutter SDK (Dart ≥ 3.12) | Builds the client | `flutter --version` |
| Linux desktop build deps | Flutter's Linux toolchain | `flutter doctor` |
| `libsecret` (with dev headers) | `flutter_secure_storage` keeps the login token in the system keyring | `pkg-config --modversion libsecret-1` |

You don't need Java or Maven to *run* the app, because the backend is built inside Docker. You need JDK 21 only to run the backend outside Docker or to run its tests.

**Debian / Ubuntu**

```sh
sudo apt install clang cmake ninja-build pkg-config libgtk-3-dev libsecret-1-dev
```

**Fedora**

```sh
sudo dnf install clang cmake ninja-build pkgconf-pkg-config gtk3-devel libsecret-devel
```

**Arch**

```sh
sudo pacman -S clang cmake ninja pkgconf gtk3 libsecret
```

**NixOS:** Flutter isn't on the PATH, so open a shell with everything the build needs. Run the client steps below inside it:

```sh
cd client
nix shell nixpkgs#flutter nixpkgs#libsecret nixpkgs#libsecret.dev nixpkgs#pkg-config
export PKG_CONFIG_PATH="$(nix eval --raw nixpkgs#libsecret.dev)/lib/pkgconfig:$PKG_CONFIG_PATH"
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
```

`JWT_SECRET` must be at least 32 bytes, or the backend refuses to start.

## 3. Start the backend

```sh
docker compose up --build -d
```

The first build takes a few minutes. This starts:

- the API on **http://localhost:8000**
- PostgreSQL on **localhost:5433** (the host port; inside Compose it's 5432)
- Redis on **localhost:6380** (presence, typing, and passing live events between backend instances)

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

On NixOS, launch the bundle inside `nix shell nixpkgs#libsecret --command ...` so it can find `libsecret` at runtime.

## 5. Try it

1. Register an account. You're signed in straight away.
2. Choose **Create a server** on Home (or **Add a server**, the + in the left rail). It comes with `#general` and a `General` voice channel.
3. In the server menu next to the server's name, choose **Invite people** to get a code. Another account can join with **Join with a code**.
4. Type in `#general` and press **Enter** to send (**Shift+Enter** for a new line). Hover a message to edit or delete it.

To see messages, typing and online dots arrive live, you need a second account somewhere else. Two copies of the client on the same machine share one keyring entry, so they end up signed in as the same person. Either run the second client on another computer (with `--dart-define=API_BASE_URL=http://<this machine's IP>:8000`), or act as the second user from `backend/requests.http` or `curl`. Messages sent that way appear in the open client straight away.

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
| Linux build fails with `libsecret-1` not found | Install the libsecret dev package (on NixOS, check `PKG_CONFIG_PATH` from step 1). |
| `flutter: command not found` on NixOS | Use the `nix shell` from step 1. |
| Client shows a connection error on login | The backend isn't up, or `API_BASE_URL` points at the wrong port. Check with `curl` (step 3). |
| Login works but isn't remembered after restart | No keyring service is running in your session. |
| "Live updates paused, reconnecting" stays up | The WebSocket can't reach `/ws`: the backend is down or restarting, or `API_BASE_URL` is wrong. It retries every few seconds. |
| Backend run with `./mvnw spring-boot:run` fails on Redis | Start it with `docker compose up -d db redis` and set `REDIS_PORT=6380`. |
