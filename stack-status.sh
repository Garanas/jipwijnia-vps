#!/usr/bin/env bash
# Shows how the server is doing: load, memory, swap, disk, containers, timers and backups. Only reads, and
# prints no settings or secrets, so its output can be shared. setup.sh installs it as
# /usr/local/bin/stack-status; how to read it is under "How the server is doing" in README.md.

set -euo pipefail

# Root for the kernel log (killed processes) and the size of the backups.
if [[ $EUID -ne 0 ]]; then
    exec sudo "$0"
fi
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin

step() { echo; echo "==> $*"; }

step "Load ($(nproc) CPU)"
uptime

step "Memory"
free -h

step "Swapping now (si and so, 5 seconds)"
vmstat 1 5

step "Out of memory in the last 7 days"
journalctl -k --since "7 days ago" --no-pager | grep -iE "out of memory|oom-kill" | tail -n 5 || echo "never"

step "Disk"
df -h /

step "Containers"
docker ps -a --format 'table {{.Names}}\t{{.Status}}'
echo
docker stats --no-stream --format 'table {{.Name}}\t{{.CPUPerc}}\t{{.MemUsage}}\t{{.MemPerc}}'

step "Docker's storage"
docker system df
echo
docker system df -v | sed -n '/^VOLUME NAME/,/^$/p'

step "Backups"
du -sh /var/backups/dansen /var/backups/koken 2>/dev/null || echo "Not every site has one yet."

step "Timers"
systemctl list-timers stack-update.timer site-backup.timer --no-pager

step "Failed services"
systemctl list-units --failed --no-legend --no-pager | grep . || echo "none"

if [[ -f /var/run/reboot-required ]]; then
    echo
    echo "An update waits for a reboot (by itself at 04:30)."
fi
