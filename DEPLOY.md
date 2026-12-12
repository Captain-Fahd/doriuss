# Deploying Doriuss

This puts the backend on the internet so friends can use it from their own machines: a rented Linux VPS runs the backend, PostgreSQL and Redis behind Caddy (automatic HTTPS), and LiveKit Cloud carries voice, video and screen share. Everything here uses `deploy/`; the root `docker-compose.yml` is for development only.

```
friends' apps ──HTTPS/WSS──► Caddy :443 ──► app :8000 ──► Postgres, Redis   (one VPS)
      └────────────── media (WebRTC, end-to-end encrypted) ──► LiveKit Cloud
                                     LiveKit Cloud ──webhooks──► https://<domain>/api/v1/livekit/webhook
```

## What you need

| Item | Notes |
|---|---|
| A VPS | 1–2 vCPU and 2 GB RAM is plenty for ~20 people, since media doesn't go through it. Any provider; Debian or Ubuntu. |
| A domain | Or a subdomain, e.g. `chat.example.com`, with an `A` (and `AAAA` if the VPS has IPv6) record pointing at the VPS. |
| LiveKit Cloud project | Free tier at cloud.livekit.io. You need its `wss://` URL, an API key and its secret. |
| An SMTP account | For password reset emails: any transactional mail provider, or your mailbox's SMTP. Optional; without it, password reset is off. |

## 1. Prepare the server

As a sudo user over SSH:

```sh
sudo apt update && sudo apt upgrade -y
# Docker Engine and the Compose plugin (docs.docker.com/engine/install)
curl -fsSL https://get.docker.com | sudo sh
sudo usermod -aG docker $USER   # log out and back in afterwards

# Firewall: SSH and the web, nothing else (Postgres and Redis are never published).
sudo apt install -y ufw
sudo ufw allow OpenSSH
sudo ufw allow 80/tcp
sudo ufw allow 443/tcp
sudo ufw allow 443/udp
sudo ufw enable
```

Docker publishes ports past `ufw`'s rules, which is why `deploy/docker-compose.yml` publishes only Caddy's. Use SSH keys and turn off password logins (`PasswordAuthentication no` in `/etc/ssh/sshd_config`).

## 2. Get the code and configure it

```sh
git clone https://github.com/Captain-Fahd/doriuss.git && cd doriuss
cp deploy/.env.example deploy/.env
chmod 600 deploy/.env
```

Fill in `deploy/.env`. Generate each secret on the server and paste it in; don't reuse your development values:

```sh
openssl rand -base64 48   # JWT_SECRET
openssl rand -base64 24   # POSTGRES_PASSWORD
openssl rand -base64 24   # REDIS_PASSWORD
```

| Setting | Value |
|---|---|
| `DOMAIN` | e.g. `chat.example.com` |
| `JWT_SECRET`, `POSTGRES_PASSWORD`, `REDIS_PASSWORD` | the generated values |
| `LIVEKIT_URL`, `LIVEKIT_API_KEY`, `LIVEKIT_API_SECRET` | from the LiveKit Cloud project (Settings → Keys). The URL starts with `wss://` |
| `MAIL_HOST`, `MAIL_PORT`, `MAIL_USERNAME`, `MAIL_PASSWORD`, `MAIL_FROM` | your SMTP account (port 587 with STARTTLS). Leave `MAIL_HOST` empty to switch password reset off |

Compose refuses to start while a required value is missing.

## 3. Start it

```sh
docker compose -f deploy/docker-compose.yml --env-file deploy/.env up -d --build
docker compose -f deploy/docker-compose.yml --env-file deploy/.env logs -f
```

Caddy fetches a certificate on first start (DNS must already point at the server). Check from your own machine:

```sh
curl -i https://chat.example.com/api/v1/ping   # 401: up, and HTTPS works
```

## 4. Point LiveKit Cloud at it

In the LiveKit Cloud project, **Settings → Webhooks**, add `https://chat.example.com/api/v1/livekit/webhook`, signed with the same API key the backend uses. That is how the backend learns who is in each call. The backend also calls LiveKit Cloud's server API (on the same host as `LIVEKIT_URL`, over HTTPS) to remove people from calls when they are removed from a server.

## 5. Build the app for your friends

The client has the server's address compiled in. Build each platform on that platform (the Windows build on a Windows machine):

```sh
cd client
flutter build windows --release --dart-define=API_BASE_URL=https://chat.example.com
flutter build linux   --release --dart-define=API_BASE_URL=https://chat.example.com
```

Share the build output (`build/windows/x64/runner/Release/`, or `build/linux/x64/release/bundle/`) as a zip. The app connects to `wss://chat.example.com/ws` for live updates on its own.

Create the first account, make a server, and send its invite code to friends. Make a trusted friend an admin from the member list if you want help moderating.

## Running it

| Task | Command (from the repo root) |
|---|---|
| Update | `git pull && docker compose -f deploy/docker-compose.yml --env-file deploy/.env up -d --build` (migrations run on start) |
| Logs | `docker compose -f deploy/docker-compose.yml --env-file deploy/.env logs -f app` (JSON lines) |
| Stop | `docker compose -f deploy/docker-compose.yml --env-file deploy/.env down` (data is kept) |
| Back up | see below |

**Backups.** Everything worth keeping is in Postgres (Redis holds only presence and similar). A nightly dump, kept off the server, is enough:

```sh
docker compose -f deploy/docker-compose.yml --env-file deploy/.env exec -T db \
  sh -c 'pg_dump -U "$POSTGRES_USER" "$POSTGRES_DB"' | gzip > doriuss-$(date +%F).sql.gz
```

Restore into an empty database with `gunzip -c <file> | docker compose ... exec -T db sh -c 'psql -U "$POSTGRES_USER" "$POSTGRES_DB"'`.

## Security notes

- **Only Caddy is reachable.** The app, Postgres and Redis have no published ports; Redis also has a password.
- **HTTPS everywhere**, with HSTS. Tokens never cross the network in the clear.
- **Real client addresses.** The `prod` profile trusts `X-Forwarded-For` only from private addresses (Caddy on the Compose network), so rate limits and the device list see real IPs. Don't publish the app's port 8000, or clients could forge that header.
- **Rate limits** slow down password guessing, invite-code guessing and reset-email spam (see `CONTEXT.md`).
- **Sessions are revocable.** Anyone can sign out a lost device from **Account**; changing or resetting a password signs out the other devices. Changing `JWT_SECRET` signs everyone out.
- **Calls are end-to-end encrypted**, so LiveKit Cloud only relays ciphertext. The keys live in this server's database: whoever runs the server could read calls (see `CONTEXT.md`, E2EE design).
- Keep the VPS patched (`unattended-upgrades` on Debian/Ubuntu) and rebuild after `git pull` to pick up base-image updates.
