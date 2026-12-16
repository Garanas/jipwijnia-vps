#!/usr/bin/env bash
# Updates the cv (jipwijnia.nl) to the latest image. The forced command of the deploy key that the
# cv workflow uses (Garanas/jipwijnia-websites, .github/workflows/cv.yml):
# setup.sh installs it root-owned as /usr/local/bin/cv-deploy, and the key's line in
# /home/deploy/.ssh/authorized_keys runs nothing else, whatever the client asks for:
#
#   command="/usr/local/bin/cv-deploy",restrict ssh-ed25519 AAAA... github-deploy-cv
#
# Only the image changes: compose.yaml and .env stay manual on purpose (see vault-deploy.sh).

set -euo pipefail

# The deploy user is not in the docker group: it runs this script as root through the sudo rule
# that setup.sh installs (/etc/sudoers.d/cv-deploy, this exact path and no arguments).
if [[ $EUID -ne 0 ]]; then
    exec sudo -n /usr/local/bin/cv-deploy
fi
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin

cd /opt/vault
docker compose pull --quiet cv
docker compose up -d cv
docker image prune -f >/dev/null
docker compose images cv
