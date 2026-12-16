#!/usr/bin/env bash
# Packs Dansen's newest database copy and its photos into /var/backups/dansen, off the volume, and
# keeps the last 30 days. The site itself writes a consistent copy of its database every day
# (dance-data:/backups, Data/DatabaseBackup.cs in Garanas/jipwijnia-websites); its image has no sqlite3 to make
# one from outside. setup.sh installs this as /usr/local/bin/dance-backup, run every night by
# dance-backup.timer. The cookie keys are left out on purpose: after a restore everyone signs in again.
#
# The archives are readable by the sudo group, so an administrator can fetch them to another machine
# (see Backups in README.md): a copy on the same VPS does not survive losing the VPS.

set -euo pipefail
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin

BACKUPS=/var/backups/dansen
KEEP_DAYS=30

cd /opt/vault
container=$(docker compose ps -q dance)
if [[ -z "$container" ]]; then
    echo "Dansen is not running: no backup." >&2
    exit 1
fi

data=$(docker inspect -f '{{range .Mounts}}{{if eq .Destination "/data"}}{{.Source}}{{end}}{{end}}' "$container")
newest=$(find "$data/backups" -maxdepth 1 -name 'dansen-*.db' 2>/dev/null | sort | tail -n 1)
if [[ -z "$newest" ]]; then
    echo "No database copy in $data/backups yet (the site makes one a few minutes after it starts)." >&2
    exit 1
fi

parts=("backups/$(basename "$newest")")
if [[ -d "$data/photos" ]]; then
    parts+=(photos)
fi

install -d -m 750 -o root -g sudo "$BACKUPS"
# Written under a temporary name first: an archive with a date in its name is a complete one.
partial=$(mktemp "$BACKUPS/.dansen-XXXXXX")
trap 'rm -f "$partial"' EXIT
tar -czf "$partial" -C "$data" "${parts[@]}"
chgrp sudo "$partial"
chmod 640 "$partial"
mv "$partial" "$BACKUPS/dansen-$(date +%F).tar.gz"

find "$BACKUPS" -maxdepth 1 -name 'dansen-*.tar.gz' -mtime +"$KEEP_DAYS" -delete
ls -lh "$BACKUPS/dansen-$(date +%F).tar.gz"
