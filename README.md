# jipwijnia-vps

Configuration of the VPS behind `jipwijnia.nl` and `*.jipwijnia.nl`: one Docker Compose stack with Traefik in front
(HTTPS via Let's Encrypt) and the sites behind it.

| Site | What | Source |
|---|---|---|
| https://vault.jipwijnia.nl | Replay vault for Supreme Commander: Forged Alliance Forever | [Garanas/faf-workshop](https://github.com/Garanas/faf-workshop) (image `ghcr.io/garanas/faf-workshop`) |
| https://dansen.jipwijnia.nl | Dansen: salsa and bachata figures count by count, with lessons and tips | [Garanas/jipwijnia-websites](https://github.com/Garanas/jipwijnia-websites), `src/Dansen` (image `ghcr.io/garanas/dansen`) |
| https://kokkerellen.jipwijnia.nl | Koken, "Kokkerellen" to visitors: recipes, searched by ingredient, and a shopping list. `koken.` goes on to it | [Garanas/jipwijnia-websites](https://github.com/Garanas/jipwijnia-websites), `src/Koken` (image `ghcr.io/garanas/koken`) |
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
| `stack-status.sh` | Shows load, memory, disk, containers and backups; installed as `/usr/local/bin/stack-status`. See How the server is doing. |
| `new-deploy-key.sh` | Makes or replaces a site's deploy key; runs on your own machine. See Deploy keys. |
| `compose.local.yaml` | Override to try the stack on your own machine, without Let's Encrypt. |

**Never commit secrets.** This repository is public: `.env` is gitignored, keys live in GitHub
secrets and on the server only. GitHub push protection is on as a second line. `main` is what the
server runs, so a ruleset protects it: no force-pushes, no deletion.

## Try it locally

```sh
docker compose -f compose.yaml -f compose.local.yaml up -d
# http://vault.localhost, Dansen at http://dansen.localhost, Koken at http://kokkerellen.localhost, the cv at http://cv.localhost, GoatCounter at http://stats.localhost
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
3. **DNS** at TransIP: `A` and `AAAA` records for `@`, `vault`, `dansen`, `kokkerellen`, `koken` (its old address) and `stats` pointing at the VPS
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

## How the server is doing

On the server, `sudo stack-status`. It only reads, and shows no settings or secrets. What to look at:

- **Memory**: `available` is what is really left; `free` is always low, because Linux uses what is spare as cache.
- **Swapping now**: `si` and `so`, leaving out the first line (the average since the last boot). Now and then is fine;
  above 0 all the time means too little memory. Swap that is merely in use is no problem.
- **Out of memory**: anything but `never` means a process was killed, the server's or a container's at its `mem_limit`.
- **Load**: the three averages, over 1, 5 and 15 minutes. Longer above the number of CPUs: work is waiting.
- **Disk**: above 80%, see under Docker's storage what is reclaimable. `docker image prune -a` removes every image
  no container uses, also the older ones to roll back to; those are still on GHCR.
- **Containers**: all `Up`, and `(healthy)` where an image checks itself.

## Releasing the vault

Releases come from the faf-workshop repository: `git push origin main:deploy/production` tests,
builds and pushes `ghcr.io/garanas/faf-workshop:latest` and `:sha-<commit>`, then its `deploy` job
connects as the user `deploy` and runs `vault-deploy` (as root, through its sudo rule): pull the
image, restart the vault. Nothing else. The commit that is live shows in the vault's footer.

Roll back by setting `VAULT_IMAGE=ghcr.io/garanas/faf-workshop:sha-<commit>` in `/opt/vault/.env`
and running `docker compose up -d`; while that pin is in place, deploys keep pulling the pinned image.

### Deploy keys (once, or to replace one)

Every site has its own key, which may only run that site's deploy script. `new-deploy-key.sh` makes one, or replaces
it, on your own machine (on Windows in Git Bash), with `gh` signed in:

```sh
bash new-deploy-key.sh vault    # or dansen, koken, home (the cv)
```

1. The GitHub environment must exist, limited to the branch that deploys:

   | Site | Repository | Environment | Branch | Runs on the server |
   |---|---|---|---|---|
   | `vault` | faf-workshop | `production` | `deploy/production` | `vault-deploy` |
   | `dansen` | jipwijnia-websites | `dansen` | `deploy/dansen` | `dance-deploy` |
   | `koken` | jipwijnia-websites | `koken` | `deploy/koken` | `koken-deploy` |
   | `home` | jipwijnia-websites | `home` | `deploy/home` | `cv-deploy` |

2. The script checks the server's host key, puts `DEPLOY_SSH_KEY`, `DEPLOY_HOST` and `DEPLOY_KNOWN_HOSTS` in that
   environment and deletes the key files: GitHub holds the only copy. Keep these secrets out of the repository's
   own: every site without a key would use them.
3. It prints a command for the server, which replaces the site's line in `/home/deploy/.ssh/authorized_keys` and leaves
   the others alone. Until it has run, the site cannot deploy.

After a reinstall the server has a new host key: put the fingerprint from
`ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub`, read on the server itself, in the script, and run it for every site.

Troubleshooting: `Permission denied (publickey)` in the deploy job → on the server,
`sudo journalctl -u ssh --since "30 min ago" | grep deploy` and
`sudo ssh-keygen -lf /home/deploy/.ssh/authorized_keys` (the fingerprints must match).
`sudo: ... can't do that` or `a password is required` → `sudo -l -U deploy` must list
`/usr/local/bin/vault-deploy ""`; rerun `setup.sh` to restore the rule.

## Releasing Dansen

Like the vault: in the jipwijnia-websites repository, `git push origin main:deploy/dansen` tests,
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
6. Its own deploy key: on your own machine, in Git Bash: `bash new-deploy-key.sh dansen` (see
   [Deploy keys](#deploy-keys-once-or-to-replace-one)), then run the command it prints on the server.

## Releasing Koken

As Dansen, from the same repository but on its own: `git push origin main:deploy/koken` tests, builds
and pushes `ghcr.io/garanas/koken:latest` and `:sha-<commit>`, then its `deploy` job runs
`koken-deploy`. Roll back with `KOKEN_IMAGE=ghcr.io/garanas/koken:sha-<commit>` in `/opt/vault/.env`
and `docker compose up -d koken`. The recipes, photos and cookie keys are in the `koken-data` volume.

### First time

In this order: an image that cannot be pulled makes `docker compose pull` fail for the whole stack.
`compose.yaml` also names the cv, so its image must exist and be public too (step 1 of [Releasing the cv](#releasing-the-cv)).

1. DNS at TransIP: `A` `37.97.229.165` and `AAAA` `2a01:7c8:fffd:f5:5054:ff:fe11:fd0d` for `kokkerellen` and `koken`.
   Without them the name falls back to TransIP's own server, and Let's Encrypt refuses the certificate.
2. GitHub, Garanas/jipwijnia-websites → Settings → Environments: `koken`, limited to the branch
   `deploy/koken`. Check that `dansen` is limited to `deploy/dansen`.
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
   docker compose ps koken && curl -fsS https://kokkerellen.jipwijnia.nl/healthz
   ```
7. Its own deploy key: on your own machine, in Git Bash: `bash new-deploy-key.sh koken` (see
   [Deploy keys](#deploy-keys-once-or-to-replace-one)), then run the command it prints on the server.
   Then run the failed job again: GitHub → Actions → Koken image → Re-run failed jobs.

### From koken. to kokkerellen.

Once, in this order: the release ends by checking the new address, so that has to work first.

1. DNS at TransIP: the same `A` and `AAAA` records for `kokkerellen` as for `koken`. Keep those of `koken`.
2. On the server, once `dig +short kokkerellen.jipwijnia.nl` gives `37.97.229.165`:
   ```sh
   cd /opt/vault
   curl -fsSL https://raw.githubusercontent.com/Garanas/jipwijnia-vps/main/compose.yaml -o compose.yaml
   sed -i 's/^KOKEN_HOST=.*/KOKEN_HOST=kokkerellen.jipwijnia.nl/' .env
   docker compose up -d koken
   curl -fsS https://kokkerellen.jipwijnia.nl/healthz    # ok; the certificate can take a minute
   ```
   Both addresses now show the site as it was.
3. Release Koken. From then on `koken.` sends visitors to the new address.

## Releasing the cv

Like Dansen, from the same repository: `git push origin main:deploy/home` tests, builds and pushes
`ghcr.io/garanas/cv:latest` and `:sha-<commit>`, then its `deploy` job connects as `deploy` with its own key and runs
`cv-deploy`. Roll back with `CV_IMAGE=ghcr.io/garanas/cv:sha-<commit>` in `/opt/vault/.env` and
`docker compose up -d cv`. The text of the cv is in the image (`src/Cv/Cv.Server/Content/cv.yaml`); there is no volume.

### First time

`jipwijnia.nl` is hosted at TransIP until step 5. Until then visitors notice nothing, and setting the DNS records
back undoes the move.

1. Release once (`git push origin main:deploy/home`) and make the package `cv` public on GitHub, or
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
4. Its own deploy key: on your own machine, in Git Bash: `bash new-deploy-key.sh home` (see
   [Deploy keys](#deploy-keys-once-or-to-replace-one)), then run the command it prints on the server.
5. DNS at TransIP: change the `A` record of `@` to `37.97.229.165` and its `AAAA` record to
   `2a01:7c8:fffd:f5:5054:ff:fe11:fd0d`. Leave `MX`, `TXT` and `www` (a `CNAME` to `@`) alone.
6. Traefik asked for the certificate when the site started, before the name pointed here, and was refused. Once
   `dig +short jipwijnia.nl` gives the new address, make it ask again:
   ```sh
   cd /opt/vault && docker compose restart traefik
   curl -fsS https://jipwijnia.nl/healthz && curl -sI https://www.jipwijnia.nl | grep -i location
   ```
7. Run the cv workflow again on GitHub (Actions → Cv image → Run workflow, branch `deploy/home`) to see the deploy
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
