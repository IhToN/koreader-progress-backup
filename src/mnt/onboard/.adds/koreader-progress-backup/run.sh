#!/bin/sh
# KOReader progress backup: entry point, started when the network comes up.
#   run.sh        waits for the connection first
#   run.sh TEST   does not

TEST=$1

. "$(dirname "$0")/config.sh"

storageMounted || exit 0

# one run at a time
Lock=/tmp/koreader-progress-backup.lock
if ! mkdir "$Lock" 2>/dev/null; then
    echo "`$Dt` another run is in progress"
    exit 0
fi
trap 'rm -rf "$Lock"' EXIT

if [ ! -f "$UserConfig" ]; then
    cp "$Home/config.tmpl" "$UserConfig"
fi

backupSpec=`readSetting BACKUP`
if [ -z "$backupSpec" ]; then
    echo "`$Dt` no BACKUP setting in $UserConfig, nothing to do"
    exit 0
fi

case "$backupSpec" in
    local:*) needsNetwork=0 ;;
    *) needsNetwork=1 ;;
esac

if [ "$TEST" = "" ] && [ "$needsNetwork" = 1 ]; then
    echo "`$Dt` waiting for internet connection"
    i=0
    until ping -c 1 -w 3 www.googleapis.com >/dev/null 2>&1; do
        i=$(($i + 1))
        if [ $i -gt 60 ]; then
            echo "`$Dt` error! no connection detected"
            exit 1
        fi
        sleep 1
    done
fi

echo "`$Dt` start"
/bin/sh "$Home/backup.sh"
result=$?
echo "`$Dt` done"
exit $result
