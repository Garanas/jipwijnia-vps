# Agent guide — jipwijnia-vps

Configuration of the VPS behind `jipwijnia.nl` and `*.jipwijnia.nl` (TransIP, Ubuntu 26.04, 37.97.229.165). The README
is the runbook; keep it in step with every change.

- **Public repository: never commit secrets** — no `.env`, keys, tokens or passwords. Settings go in
  `.env.example` with empty or default values; real values live in `/opt/vault/.env` on the server
  and in GitHub secrets.
- The server fetches files from `main` via `raw.githubusercontent.com` (`setup.sh`, the
  `compose.yaml` + `traefik-dynamic.yaml` update in the README): what is on `main` is what the
  server should run. A new file the stack needs must be fetched in both places; a script the server
  runs (`vault-deploy.sh`, `dance-deploy.sh`, `koken-deploy.sh`, `cv-deploy.sh`, `stack-update.sh`, `site-backup.sh`, `stack-status.sh`) is installed by `setup.sh`.
  `new-deploy-key.sh` is for your own machine, not the server; a new site gets a line in it.
- `setup.sh` must stay idempotent and must never lock the admin out: root/password SSH only goes off
  once the admin user has a key and can sudo.
- Only Traefik publishes ports. Sites get Traefik labels and their own network shared with Traefik,
  never `ports:` (Docker bypasses `ufw`). Nothing gets the Docker socket but `socket-proxy`, which
  allows `GET` only.
- Rolling out `compose.yaml` stays manual. The automated paths are the deploy keys of the vault,
  Dansen, Koken and the cv, forced to `vault-deploy` / `dance-deploy` / `koken-deploy` / `cv-deploy` (the `.sh` files here: image pull +
  restart of that one service, root via a no-arguments sudo rule; `deploy` stays out of the `docker` group), and `stack-update.timer` (`stack-update.sh`: weekly
  pull of every other image under its existing tag). Don't widen what a CI key can do.
- Shell: bash, `set -euo pipefail`, LF line endings, must pass shellcheck (`.github/workflows/check.yml`).
- An agent cannot SSH in non-interactively (the admin key has a passphrase): give the user the
  commands to run and ask for the output.
