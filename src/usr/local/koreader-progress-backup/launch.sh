#!/bin/sh
# Started by udev when the network comes up. This is the only part of the
# plugin on the system partition: everything else is on the user storage.

# udev kills slow scripts
if [ "$SETSID" != "1" ]; then
    SETSID=1 setsid "$0" "$@" &
    exit
fi

Data=/mnt/onboard/.adds/koreader-progress-backup

# without the user storage (e.g. while connected to a computer) there is nothing to do
grep -q ' /mnt/onboard ' /proc/mounts || exit 0

if grep -q '^UNINSTALL$' "$Data/config" 2>/dev/null; then
    rm -f /etc/udev/rules.d/97-koreader-progress-backup.rules
    rm -rf /usr/local/koreader-progress-backup
    exit 0
fi

[ -f "$Data/run.sh" ] || exit 0
exec /bin/sh "$Data/run.sh" > "$Data/backup.log" 2>&1
