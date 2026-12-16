#!/usr/bin/env bash
# Updates Koken to the latest image. The forced command of the deploy key that the Koken image
# workflow uses (Garanas/jipwijnia-websites, .github/workflows/koken.yml): setup.sh installs it
# root-owned as /usr/local/bin/koken-deploy, and the key's line in /home/deploy/.ssh/authorized_keys
# runs nothing else, whatever the client asks for:
#
#   command="/usr/local/bin/koken-deploy",restrict ssh-ed25519 AAAA... github-deploy-koken
#
# Only the image changes: compose.yaml and .env stay manual on purpose (see vault-deploy.sh).

set -euo pipefail

# The deploy user is not in the docker group: it runs this script as root through the sudo rule
# that setup.sh installs (/etc/sudoers.d/koken-deploy, this exact path and no arguments).
if [[ $EUID -ne 0 ]]; then
    exec sudo -n /usr/local/bin/koken-deploy
fi
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin

cd /opt/vault
docker compose pull --quiet koken
docker compose up -d koken
docker image prune -f >/dev/null
docker compose images koken
