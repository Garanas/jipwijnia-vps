# jipwijnia-vps

Configuration of the VPS behind `jipwijnia.nl` and `*.jipwijnia.nl`: one Docker Compose stack with Traefik in front
(HTTPS via Let's Encrypt) and the sites behind it.

| Site | What | Source |
|---|---|---|
| https://vault.jipwijnia.nl | Replay vault for Supreme Commander: Forged Alliance Forever | [Garanas/faf-workshop](https://github.com/Garanas/faf-workshop) (image `ghcr.io/garanas/faf-workshop`) |
| https://dansen.jipwijnia.nl | Dansen: salsa and bachata figures count by count, with lessons and tips | [Garanas/jipwijnia-websites](https://github.com/Garanas/jipwijnia-websites), `src/Dansen` (image `ghcr.io/garanas/dansen`) |
| https://koken.jipwijnia.nl | Koken: recipes, searched by ingredient, and a shopping list | [Garanas/jipwijnia-websites](https://github.com/Garanas/jipwijnia-websites), `src/Koken` (image `ghcr.io/garanas/koken`) |
| https://jipwijnia.nl | The cv, links to the other sites, and tools for developers. `www.` redirects to it | The same repository, `src/Cv` (image `ghcr.io/garanas/cv`) |
| https://stats.jipwijnia.nl | Visitor statistics ([GoatCounter](https://www.goatcounter.com)): no cookies, no personal data | `arp242/goatcounter` |

The server: TransIP VPS (1 vCPU, 1 GB), Ubuntu 26.04 LTS. Plenty: the vault parses replays in the
visitor's browser and only serves files. Measured: Traefik ~30 MB, the vault ~20 MB, GoatCounter ~45 MB.

| File | What |
|---|---|
| `compose.yaml` | The stack: Traefik (HTTP → HTTPS, a certificate per host name) with a read-only Docker socket proxy, the vault, Dansen, Koken, the cv, GoatCounter, error pages. Lives in `/opt/vault` on the server. |
| `.env.example` | Settings next to `compose.yaml` (`ACME_EMAIL`, host names, the images, and the password hashes of Dansen and Koken). The real `.env` exists only on the server. |
| `setup.sh` | One-time setup of a fresh Ubuntu VPS: admin user, SSH keys only, firewall, automatic updates, swap, Docker, the `deploy` user, `/opt/vault`, weekly image updates, nightly backups of Dansen and Koken. Safe to run again. |
| `traefik-dynamic.yaml` | Traefik settings that belong to no single site: security headers (HSTS), compression and error pages on every site, a 404 page for unknown host names. Next to `compose.yaml` on the server. |
| `vault-deploy.sh` | Pulls the vault image and restarts it; installed as `/usr/local/bin/vault-deploy`, the only command the deploy key may run (as root, through a sudo rule). |
| `dance-deploy.sh` | The same for Dansen: installed as `/usr/local/bin/dance-deploy`, the only command Dansen's deploy key may run. |
| `koken-deploy.sh` | The same for Koken: `/usr/local/bin/koken-deploy`. |
| `cv-deploy.sh` | The same for the cv: installed as `/usr/local/bin/cv-deploy`, the only command the cv's deploy key may run. |
| `stack-update.sh` | Pulls new images for everything but the vault, Dansen, Koken and the cv and restarts what changed; installed as `/usr/local/bin/stack-update`, run weekly by `stack-update.timer`. |
| `site-backup.sh` | Packs the newest database copy and the photos of Dansen and Koken into `/var/backups/dansen` and `/var/backups/koken`; installed as `/usr/local/bin/site-backup`, run nightly by `site-backup.timer`. See Backups. |
| `compose.local.yaml` | Override to try the stack on your own machine, without Let's Encrypt. |

**Never commit secrets.** This repository is public: `.env` is gitignored, keys live in GitHub
secrets and on the server only. GitHub push protection is on as a second line. `main` is what the
server runs, so a ruleset protects it: no force-pushes, no deletion.

## Try it locally

```sh
docker compose -f compose.yaml -f compose.local.yaml up -d
# http://vault.localhost, Dansen at http://dansen.localhost, Koken at http://koken.localhost, the cv at http://cv.localhost, GoatCounter at http://stats.localhost
docker compose -f compose.yaml -f compose.local.yaml down
```

To try an unreleased vault, build it in faf-workshop (`docker build -t faf-workshop:local .`) and
start with `VAULT_IMAGE=faf-workshop:local`. For Dansen, build in jipwijnia-websites
(`docker build -f src/Dansen/Dockerfile -t dansen:local .`) and use `DANCE_IMAGE=dansen:local`;
for Koken `src/Koken/Dockerfile` and `KOKEN_IMAGE=koken:local`, for the cv `src/Cv/Dockerfile` and `CV_IMAGE=cv:local`.

## First-time server setup

1. **VPS**: install Ubuntu LTS from the TransIP panel with your SSH **public** key. TransIP creates a
   user with passwordless sudo and mails its name (here `willemwijnia`); root login is off.
   On your machine, `~/.ssh/config`:
   ```
   Host vps
       HostName 37.97.229.165
       User willemwijnia
       IdentityFile ~/.ssh/transip-id-ed25519
       IdentitiesOnly yes
   ```
2. **Setup**: `ssh vps`, then
   ```sh
   curl -fsSL https://raw.githubusercontent.com/Garanas/jipwijnia-vps/main/setup.sh -o setup.sh
   sudo bash setup.sh willemwijnia
   ```
   Keep the session open until `ssh vps` works in a second terminal. Log in again before using
   `docker` (the group membership is new), and `sudo reboot` if `/var/run/reboot-required` exists.
3. **DNS** at TransIP: `A` and `AAAA` records for `@`, `vault`, `dansen`, `koken` and `stats` pointing at the VPS
   (`37.97.229.165`, `2a01:7c8:fffd:f5:5054:ff:fe11:fd0d`). `www` is a `CNAME` to `@` and follows. Leave `MX` and the `TXT` records alone: the mail
   stays at TransIP.
4. **Stack**: fill in `ACME_EMAIL` in `/opt/vault/.env`. Create the GoatCounter site and your
   account *before* the first start, so nobody else can open its setup wizard (it asks for a
   password), then start everything:
   ```sh
   cd /opt/vault
   docker compose run --rm goatcounter db create site -createdb -vhost=stats.jipwijnia.nl -user.email=<you>
   docker compose up -d
   ```
   Traefik requests a certificate per host name on the first HTTPS request.
5. **Deploy keys** for the vault, Dansen, Koken and the cv, and the administrator passwords of Dansen and Koken: see below.

What `setup.sh` leaves you with: SSH with keys only (`MaxAuthTries 3`, no root, only members of
`sudo` and `deploy`), `ufw` allowing only 22 (rate limited), 80 and 443, unattended upgrades for
Ubuntu and Docker Engine with a reboot at 04:30 when needed, 2 GB swap, container logs capped at
3 × 10 MB, `no-new-privileges` for every container, and `.env` readable only by you. Mind that
ports published by Docker bypass `ufw`: only Traefik publishes ports; every site is reached
through it.

How the stack is locked down:
- Traefik reads containers through `socket-proxy`, which allows only `GET` on containers and events;
  the Docker socket itself would make a Traefik bug root on the host.
- Each site shares a network only with Traefik, not with the other sites. The networks Traefik is
  published from have IPv6, so IPv6 visitors keep their own address (rate limits, statistics).
- The vault, Dansen, Koken and the cv run as UID 1654, read-only (Dansen and Koken write only to their data volume), without
  capabilities, whatever their images say: the image is the part CI can change.
- Every site gets HSTS (HTTPS only, for a year), `X-Content-Type-Options: nosniff`,
  `X-Frame-Options: DENY` and a `Referrer-Policy` from `traefik-dynamic.yaml`. Only the
  host names on this server, without `includeSubDomains`.
- The `deploy` user is not in the `docker` group; its keys run `vault-deploy`,
  `dance-deploy`, `koken-deploy` and `cv-deploy` as root through `/etc/sudoers.d/` (those paths, no arguments). A key added without
  `command=` would give an ordinary shell, not root.
- `stack-update.timer` pulls new images for every service but the vault, Dansen, Koken and the cv on Sunday at 04:00
  (`systemctl list-timers stack-update`, `journalctl -u stack-update`). Unattended upgrades do not
  touch images. Moving to a new minor version (e.g. `traefik:v3.8`) is a change to `compose.yaml`.

What visitors get from `traefik-dynamic.yaml`, on every site: compression (zstd, brotli or gzip) for
what the site does not compress itself, and an error page (`error-pages`, template `app-down`;
others: `ghost`, `l7`, `noise`, … via `TEMPLATE_NAME`) instead of Traefik's bare text when a site
answers 502–504, e.g. during a restart. Other statuses pass untouched: the vault's app reads its
API's 4xx answers as JSON. Host names nobody serves, and the bare IP address, get a 404 page; so does
a site whose container is being replaced, for the second or two it does not exist.

## Changing the stack

Edit `compose.yaml` (or `traefik-dynamic.yaml`) here, push to `main`, then on the server:

```sh
cd /opt/vault
for f in compose.yaml traefik-dynamic.yaml; do
    curl -fsSL "https://raw.githubusercontent.com/Garanas/jipwijnia-vps/main/$f" -o "$f"
done
docker compose pull && docker compose up -d
```

This stays manual on purpose: a compose file can mount the host, so it is not for a CI key. A
service that leaves a network behind (e.g. after a rename) needs a `docker network rm vault_<name>`.

## Releasing the vault

Releases come from the faf-workshop repository: `git push origin main:deploy/production` tests,
builds and pushes `ghcr.io/garanas/faf-workshop:latest` and `:sha-<commit>`, then its `deploy` job
connects as the user `deploy` and runs `vault-deploy` (as root, through its sudo rule): pull the
image, restart the vault. Nothing else. The commit that is live shows in the vault's footer.

Roll back by setting `VAULT_IMAGE=ghcr.io/garanas/faf-workshop:sha-<commit>` in `/opt/vault/.env`
and running `docker compose up -d`; while that pin is in place, deploys keep pulling the pinned image.

### Deploy key (once, or to replace it)

1. A key pair just for GitHub, without a passphrase (on your own machine):
   ```sh
   ssh-keygen -t ed25519 -N "" -C github-deploy -f github-deploy
   ```
2. On the server, restrict the key to that one command. The file must be called exactly
   `authorized_keys`. It also holds the keys of Dansen, Koken and the cv: add the line with `tee -a`, and to replace a key,
   edit the file (`sudo nano /home/deploy/.ssh/authorized_keys`) rather than overwriting it:
   ```sh
   echo 'command="/usr/local/bin/vault-deploy",restrict <contents of github-deploy.pub>' \
       | sudo tee -a /home/deploy/.ssh/authorized_keys
   ```
3. faf-workshop on GitHub → Settings → Environments → `production` (limited to the
   `deploy/production` branch), three environment **secrets**:
   - `DEPLOY_SSH_KEY`: the contents of `github-deploy` (the private key);
   - `DEPLOY_HOST`: `37.97.229.165`;
   - `DEPLOY_KNOWN_HOSTS`: the output of `ssh-keyscan -t ed25519 37.97.229.165`, after checking its
     fingerprint against `ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub` on the server
     (currently `SHA256:U2iklDQJd4lLVa5BtQpqExV1J1wiSnP3a+/j/DBR0mo`).
4. Delete both key files from your machine; GitHub holds the only copy.

Troubleshooting: `Permission denied (publickey)` in the deploy job → on the server,
`sudo journalctl -u ssh --since "30 min ago" | grep deploy` and
`sudo ssh-keygen -lf /home/deploy/.ssh/authorized_keys` (the fingerprints must match).
`sudo: ... can't do that` or `a password is required` → `sudo -l -U deploy` must list
`/usr/local/bin/vault-deploy ""`; rerun `setup.sh` to restore the rule.

## Releasing Dansen

Like the vault: in the jipwijnia-websites repository, `git push origin main:deploy/production` tests,
builds and pushes `ghcr.io/garanas/dansen:latest` and `:sha-<commit>`, then its `deploy` job connects
as `deploy` with its own key and runs `dance-deploy`: pull the image, restart Dansen.
Roll back with `DANCE_IMAGE=ghcr.io/garanas/dansen:sha-<commit>` in `/opt/vault/.env`
and `docker compose up -d dance`.

The figures are in the image; the diary, lessons, tips, photos and the keys of the sign-in cookie
are in the `dance-data` volume. A new image runs its database migrations when it starts.

### First time

1. DNS: an A record (and AAAA) for `dansen.jipwijnia.nl` pointing at the VPS.
2. The image must exist on GHCR and be public (GitHub → the package → Package settings →
   visibility), or `docker compose pull` fails for the whole stack. So release Dansen once first;
   its deploy job fails until step 6 is done, which is fine.
3. On the server, rerun `setup.sh` (it installs `dance-deploy` and its sudo rule), or by hand:
   ```sh
   sudo curl -fsSL https://raw.githubusercontent.com/Garanas/jipwijnia-vps/main/dance-deploy.sh -o /usr/local/bin/dance-deploy
   sudo chmod 755 /usr/local/bin/dance-deploy
   echo 'deploy ALL=(root) NOPASSWD: /usr/local/bin/dance-deploy ""' | sudo tee /etc/sudoers.d/dance-deploy
   sudo chmod 440 /etc/sudoers.d/dance-deploy && sudo visudo -c
   ```
4. The administrator's password hash (for `/beheer`, where lessons and tips are edited):
   ```sh
   docker run --rm -it ghcr.io/garanas/dansen hash-password
   ```
   In `/opt/vault/.env`, with single quotes (the hash contains `$`):
   `DANCE_ADMIN_PASSWORD_HASH='pbkdf2-sha256$210000$…'`, plus `DANCE_HOST` and `DANCE_IMAGE`
   from `.env.example`.
5. Roll out `compose.yaml` as under [Changing the stack](#changing-the-stack).
6. Its own deploy key, as for the vault:
   `ssh-keygen -t ed25519 -N "" -C github-deploy-dance -f github-deploy-dance`, then on the server
   ```sh
   echo 'command="/usr/local/bin/dance-deploy",restrict <contents of github-deploy-dance.pub>' \
       | sudo tee -a /home/deploy/.ssh/authorized_keys
   ```
   and in Garanas/jipwijnia-websites on GitHub → Settings → Environments → `production` (limited to
   `deploy/production`) the secrets `DEPLOY_SSH_KEY` (the private key), `DEPLOY_HOST` and
   `DEPLOY_KNOWN_HOSTS` (the same values as for the vault). Delete both key files afterwards.

## Releasing Koken

As Dansen, from the same repository but on its own: `git push origin main:deploy/koken` tests, builds
and pushes `ghcr.io/garanas/koken:latest` and `:sha-<commit>`, then its `deploy` job runs
`koken-deploy`. Roll back with `KOKEN_IMAGE=ghcr.io/garanas/koken:sha-<commit>` in `/opt/vault/.env`
and `docker compose up -d koken`. The recipes, photos and cookie keys are in the `koken-data` volume.

### First time

In this order: an image that cannot be pulled makes `docker compose pull` fail for the whole stack.
`compose.yaml` also names the cv, so its image must exist and be public too (step 1 of [Releasing the cv](#releasing-the-cv)).

1. DNS at TransIP: `A` `37.97.229.165` and `AAAA` `2a01:7c8:fffd:f5:5054:ff:fe11:fd0d` for `koken`.
   Without them the name falls back to TransIP's own server, and Let's Encrypt refuses the certificate.
2. GitHub, Garanas/jipwijnia-websites → Settings → Environments: `koken`, limited to the branch
   `deploy/koken`. Check that `production` is limited to `deploy/production`.
3. Release once, in a clone of jipwijnia-websites: `git push origin main:deploy/koken`. The image is
   made; the deploy job fails until step 7, which is fine.
4. Make the image public: GitHub → your packages → `koken` → Package settings → Change visibility.
5. On the server, the new scripts and timers, then the password hash:
   ```sh
   curl -fsSL https://raw.githubusercontent.com/Garanas/jipwijnia-vps/main/setup.sh -o setup.sh
   sudo bash setup.sh willemwijnia
   docker run --rm -it ghcr.io/garanas/koken hash-password
   nano /opt/vault/.env    # KOKEN_ADMIN_PASSWORD_HASH='pbkdf2-sha256$210000$…', with the single quotes
   ```
   `setup.sh` restarts Docker, so every site is away for a moment.
6. Roll out (`setup.sh` already fetched `compose.yaml`), and look:
   ```sh
   cd /opt/vault && docker compose pull && docker compose up -d
   docker compose ps koken && curl -fsS https://koken.jipwijnia.nl/healthz
   ```
7. Its own deploy key, on your own machine. The last line prints what goes on the server:
   ```sh
   ssh-keygen -t ed25519 -N "" -C github-deploy-koken -f github-deploy-koken
   gh secret set DEPLOY_SSH_KEY --repo Garanas/jipwijnia-websites --env koken < github-deploy-koken
   gh secret set DEPLOY_HOST --repo Garanas/jipwijnia-websites --env koken --body 37.97.229.165
   ssh-keyscan -t ed25519 37.97.229.165 > known-hosts-vps
   ssh-keygen -lf known-hosts-vps    # must be the fingerprint under Deploy key above
   gh secret set DEPLOY_KNOWN_HOSTS --repo Garanas/jipwijnia-websites --env koken < known-hosts-vps
   cat github-deploy-koken.pub
   ```
   On the server:
   ```sh
   echo 'command="/usr/local/bin/koken-deploy",restrict <contents of github-deploy-koken.pub>' \
       | sudo tee -a /home/deploy/.ssh/authorized_keys
   ```
   Delete the key files, then run the failed job again: GitHub → Actions → Koken image → Re-run failed jobs.

## Releasing the cv

Like Dansen, from the same repository: `git push origin main:deploy/cv` tests, builds and pushes
`ghcr.io/garanas/cv:latest` and `:sha-<commit>`, then its `deploy` job connects as `deploy` with its own key and runs
`cv-deploy`. Roll back with `CV_IMAGE=ghcr.io/garanas/cv:sha-<commit>` in `/opt/vault/.env` and
`docker compose up -d cv`. The text of the cv is in the image (`src/Cv/Cv.Server/Content/cv.yaml`); there is no volume.

### First time

`jipwijnia.nl` is hosted at TransIP until step 5. Until then visitors notice nothing, and setting the DNS records
back undoes the move.

1. Release once (`git push origin main:deploy/cv`) and make the package `cv` public on GitHub, or
   `docker compose pull` fails for the whole stack; the same goes for the image of Koken. The deploy job fails until step 4 is done, which is fine.
2. On the server, rerun `setup.sh` (it installs `cv-deploy` and its sudo rule, and fetches `compose.yaml`):
   ```sh
   curl -fsSL https://raw.githubusercontent.com/Garanas/jipwijnia-vps/main/setup.sh -o setup.sh
   sudo bash setup.sh willemwijnia
   ```
   Then start the site and look at it before anybody else does:
   ```sh
   cd /opt/vault && docker compose pull && docker compose up -d
   curl -sk --resolve jipwijnia.nl:443:127.0.0.1 https://jipwijnia.nl/healthz    # ok
   ```
   To see it in a browser first, put `37.97.229.165 jipwijnia.nl` in your own hosts file for a moment.
3. Keep a copy of what is on the old hosting, if you want it.
4. Its own deploy key: `ssh-keygen -t ed25519 -N "" -C github-deploy-cv -f github-deploy-cv`, then on the server
   ```sh
   echo 'command="/usr/local/bin/cv-deploy",restrict <contents of github-deploy-cv.pub>' \
       | sudo tee -a /home/deploy/.ssh/authorized_keys
   ```
   and in Garanas/jipwijnia-websites on GitHub → Settings → Environments → `cv` (limited to `deploy/cv`) the secrets
   `DEPLOY_SSH_KEY` (the private key), `DEPLOY_HOST` and `DEPLOY_KNOWN_HOSTS` (the same values as for the vault).
   Delete both key files afterwards.
5. DNS at TransIP: change the `A` record of `@` to `37.97.229.165` and its `AAAA` record to
   `2a01:7c8:fffd:f5:5054:ff:fe11:fd0d`. Leave `MX`, `TXT` and `www` (a `CNAME` to `@`) alone.
6. Traefik asked for the certificate when the site started, before the name pointed here, and was refused. Once
   `dig +short jipwijnia.nl` gives the new address, make it ask again:
   ```sh
   cd /opt/vault && docker compose restart traefik
   curl -fsS https://jipwijnia.nl/healthz && curl -sI https://www.jipwijnia.nl | grep -i location
   ```
7. Run the cv workflow again on GitHub (Actions → Cv image → Run workflow, branch `deploy/cv`) to see the deploy
   job succeed.

## Adding a site

Add a service with its own labels and its own network, and add that network to Traefik's
`networks:`; Traefik picks it up and requests its certificate:

```yaml
services:
  traefik:
    networks: [socket, vault, dance, koken, cv, stats, errors, website]   # the existing ones, plus the new one

  website:
    image: nginx:alpine
    restart: unless-stopped
    volumes:
      - ./website:/usr/share/nginx/html:ro
    networks: [website]
    labels:
      traefik.enable: "true"
      traefik.http.routers.website.rule: Host(`website.jipwijnia.nl`)
      traefik.http.routers.website.entrypoints: websecure

networks:
  website:
    enable_ipv6: true
```

Then point its DNS records at the VPS. Never give a site `ports:`; Traefik is the only way in. A
site without a network shared with Traefik gets a `504 Gateway Timeout`.

## Backups

Only the volumes hold state: `dance-data` (Dansen's diary, lessons, tips and photos — worth keeping),
`koken-data` (the recipes and their photos — worth keeping),
`goatcounter` (the statistics — worth keeping) and `letsencrypt`
(certificates; Traefik requests new ones if lost). Everything else is in this repository or in an
image. Use TransIP's VPS snapshots/backups for the whole server.

**Dansen and Koken** also back themselves up: each site writes a consistent copy of its database every day
(`/backups` on its volume, the last 7), and `site-backup.timer` packs the newest copy with the photos
into `/var/backups/dansen/dansen-<date>.tar.gz` and `/var/backups/koken/koken-<date>.tar.gz` every night at 05:15 (30 days; readable by the sudo
group). The cookie keys are left out: after a restore everyone signs in again. Run it by hand with
`sudo site-backup`; see what it did with `journalctl -u site-backup`.

A copy on the VPS does not survive losing the VPS (or the TransIP account). Fetch one now and then
to another machine, for example from your own computer:

```bash
scp willemwijnia@<server>:/var/backups/dansen/dansen-$(date +%F).tar.gz .
scp willemwijnia@<server>:/var/backups/koken/koken-$(date +%F).tar.gz .
```

To restore an archive (try it once, so you know it works). For Koken: `koken` instead of `dansen` in the
names, volume `vault_koken-data`, service `koken`.

```bash
cd /opt/vault
sudo mkdir -p /tmp/dansen-restore
sudo tar -xzf /var/backups/dansen/dansen-<date>.tar.gz -C /tmp/dansen-restore
data=$(docker volume inspect -f '{{.Mountpoint}}' vault_dance-data)
docker compose stop dance
sudo cp /tmp/dansen-restore/backups/dansen-*.db "$data/dansen.db"
sudo rm -f "$data/dansen.db-wal" "$data/dansen.db-shm"
sudo cp -r /tmp/dansen-restore/photos/. "$data/photos/"
sudo chown -R 1654:1654 "$data"
docker compose start dance
sudo rm -r /tmp/dansen-restore
```
