#!/usr/bin/env bash
# Packs the newest database copy and the photos of Dansen and Koken into /var/backups/<site>, off the
# volumes, and keeps the last 30 days. The sites themselves write a consistent copy of their database
# every day (/backups on their volume, DatabaseBackup.cs in Garanas/jipwijnia-websites); their images
# have no sqlite3 to make one from outside. setup.sh installs this as /usr/local/bin/site-backup, run
# every night by site-backup.timer. The cookie keys are left out on purpose: after a restore everyone
# signs in again.
#
# The archives are readable by the sudo group, so an administrator can fetch them to another machine
# (see Backups in README.md): a copy on the same VPS does not survive losing the VPS.

set -euo pipefail
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin

KEEP_DAYS=30
partial=""
trap 'rm -f "$partial"' EXIT
cd /opt/vault

# backup <service in compose.yaml> <name of the database and the archives>
# Returns 1 with the reason when there is nothing to pack; every other error stops the script.
backup() {
    local service=$1 site=$2 container data newest backups archive
    local -a parts
    container=$(docker compose ps -q "$service")
    if [[ -z "$container" ]]; then
        echo "$site is not running: no backup." >&2
        return 1
    fi

    data=$(docker inspect -f '{{range .Mounts}}{{if eq .Destination "/data"}}{{.Source}}{{end}}{{end}}' "$container")
    newest=$(find "$data/backups" -maxdepth 1 -name "$site-*.db" 2>/dev/null | sort | tail -n 1 || true)
    if [[ -z "$newest" ]]; then
        echo "No database copy in $data/backups yet ($site makes one a few minutes after it starts)." >&2
        return 1
    fi

    parts=("backups/$(basename "$newest")")
    if [[ -d "$data/photos" ]]; then
        parts+=(photos)
    fi

    backups=/var/backups/$site
    archive="$backups/$site-$(date +%F).tar.gz"
    # "|| exit": set -e does not work inside a function whose result is tested, as below.
    install -d -m 750 -o root -g sudo "$backups" || exit
    # Written under a temporary name first: an archive with a date in its name is a complete one.
    partial=$(mktemp "$backups/.$site-XXXXXX") || exit
    tar -czf "$partial" -C "$data" "${parts[@]}" || exit
    chgrp sudo "$partial" || exit
    chmod 640 "$partial" || exit
    mv "$partial" "$archive" || exit

    find "$backups" -maxdepth 1 -name "$site-*.tar.gz" -mtime +"$KEEP_DAYS" -delete || exit
    ls -lh "$archive"
}

# One site that cannot be packed does not keep the other from it; the unit still ends as failed.
failed=0
backup dance dansen || failed=1
backup koken koken || failed=1
exit "$failed"
