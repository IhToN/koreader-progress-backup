#!/bin/sh
# Backs up the KOReader reading progress (the "*.sdr" sidecar directories
# found on the user storage) and restores the sidecars that went missing.
#
# Settings, in the file "config":
#   BACKUP=<backend>[:<target>]   e.g. BACKUP=gdrive or BACKUP=local:/mnt/onboard/backups
#   USER=<name>                   optional, one folder per user (default: device serial)
#   KEEP=<number>                 optional, backups to keep (default: 10)
#
# A backend is a script named backend_<backend>.sh, called as:
#   backend_<backend>.sh <target> <user> put <local file> <remote name>
#   backend_<backend>.sh <target> <user> get <remote name> <local file>
#   backend_<backend>.sh <target> <user> list            (one remote name per line)
#   backend_<backend>.sh <target> <user> delete <remote name>

. "$(dirname "$0")/config.sh"

backupSpec=`readSetting BACKUP`
if [ -z "$backupSpec" ]; then
    exit 0
fi

backend=`printf '%s' "$backupSpec" | sed 's/:.*//'`
target=`printf '%s' "$backupSpec" | sed -n 's/^[^:]*://p'`
backendScript="$Home/backend_$backend.sh"
if [ ! -f "$backendScript" ]; then
    echo "unknown backend '$backend'"
    exit 1
fi

user=`readSetting USER`
if [ -z "$user" ]; then
    user="$DeviceId"
fi
user=`printf '%s' "$user" | sed 's/[^A-Za-z0-9._-]/_/g'`
if [ -z "$user" ]; then
    echo "no user name and no device id, giving up"
    exit 1
fi

keep=`readSetting KEEP`
case "$keep" in
    ''|*[!0-9]*|0) keep=10 ;;
esac

Work="/tmp/koreader-progress-backup.$$"
lastArchive="$State/last.tar.gz"
lastSignature="$State/last.md5"

mkdir -p "$State"
rm -rf "$Work"
mkdir -p "$Work"

store() {
    /bin/sh "$backendScript" "$target" "$user" "$@"
}

giveUp() {
    echo "$1"
    rm -rf "$Work"
    exit 1
}

# list the sidecar directories below $1, relative to it. The system
# directories of the device and the plugin itself are left out.
listSidecars() {
    [ -d "$1" ] || return
    (cd "$1" && find . -type d -name '*.sdr') | sed 's|^\./||' |
    grep -v -E '^(\.kobo|\.kobo-images|\.adds/koreader-progress-backup)/' |
    grep -v '\.sdr/'
}

# does the book that belongs to the sidecar directory $1 exist?
bookExists() {
    base=`printf '%s' "$1" | sed 's/\.sdr$//'`
    for candidate in "$base".*; do
        case "$candidate" in
            *.sdr) ;;
            *) [ -f "$candidate" ] && return 0 ;;
        esac
    done
    return 1
}

# may the sidecar $1 (relative to the user storage) be restored?
# - the ones KOReader keeps in its own directory: when KOReader is installed
# - the ones next to a book: when the book is there
restorable() {
    case "$1" in
        .adds/koreader/*) [ -d "$Root/.adds/koreader" ] ;;
        *) bookExists "$Root/$1" ;;
    esac
}

# a checksum of the staged files, to tell whether anything changed
stageSignature() {
    (cd "$Work/stage" && find . -type f | sort |
    while IFS= read -r file; do
        echo "$file"
        md5sum < "$file"
    done) | md5sum | sed 's/ .*//'
}

### 1. restore the sidecars that are missing, from the last backup

if [ ! -f "$lastArchive" ]; then
    # nothing known locally (new or reset device): look for a backup on the remote.
    # Without an answer nothing is backed up, as the new backup would not
    # contain the progress that is only in the remote ones.
    if ! store list > "$Work/remote.list"; then
        giveUp "the remote cannot be reached, will retry on the next connection"
    fi
    latest=`grep '^progress-.*\.tar\.gz$' "$Work/remote.list" | sort | tail -n 1`
    if [ -n "$latest" ]; then
        echo "fetching $latest"
        if store get "$latest" "$Work/fetched.tar.gz" && [ -s "$Work/fetched.tar.gz" ]; then
            storageMounted || giveUp "the user storage is gone, stopping"
            mv "$Work/fetched.tar.gz" "$lastArchive"
        else
            giveUp "could not fetch $latest, will retry on the next connection"
        fi
    fi
fi

if [ -f "$lastArchive" ]; then
    mkdir -p "$Work/restore"
    if gzip -dc "$lastArchive" | tar -xf - -C "$Work/restore"; then
        restoreOk=1
        listSidecars "$Work/restore/onboard" > "$Work/restore.list"
        while IFS= read -r sidecar; do
            [ -e "$Root/$sidecar" ] && continue
            restorable "$sidecar" || continue
            storageMounted || giveUp "the user storage is gone, stopping"
            echo "restoring $sidecar"
            mkdir -p "$Root/`dirname "$sidecar"`"
            cp -Rp "$Work/restore/onboard/$sidecar" "$Root/$sidecar"
        done < "$Work/restore.list"
    else
        echo "the last backup cannot be read, not restoring"
    fi
fi

### 2. back up the current sidecars, if they changed since the last backup

mkdir -p "$Work/stage/onboard"
# start from the last backup: the progress of a book that is not on the device
# at the moment stays in the backups, and comes back with the book
if [ "$restoreOk" = 1 ] && [ -d "$Work/restore/onboard" ]; then
    cp -Rp "$Work/restore/onboard/." "$Work/stage/onboard/"
fi
listSidecars "$Root" > "$Work/current.list"
while IFS= read -r sidecar; do
    mkdir -p "$Work/stage/onboard/`dirname "$sidecar"`"
    rm -rf "$Work/stage/onboard/$sidecar"
    cp -Rp "$Root/$sidecar" "$Work/stage/onboard/$sidecar"
done < "$Work/current.list"

# a half-read storage must not become a backup
storageMounted || giveUp "the user storage is gone, stopping"

signature=`stageSignature`
fileCount=`cd "$Work/stage" && find . -type f | wc -l | tr -d ' '`

if [ "$fileCount" -eq 0 ]; then
    echo "no reading progress found, nothing to back up"
elif [ -f "$lastSignature" ] && [ "`cat "$lastSignature"`" = "$signature" ]; then
    echo "no change since the last backup"
else
    name="progress-`date +%Y%m%d-%H%M%S`.tar.gz"
    if (cd "$Work/stage" && tar -cf - onboard) | gzip > "$Work/$name" && store put "$Work/$name" "$name"; then
        echo "saved $name for user $user ($fileCount files)"
        storageMounted || giveUp "the user storage is gone, stopping"
        mv "$Work/$name" "$lastArchive"
        echo "$signature" > "$lastSignature"

        # remove the oldest backups
        backups=`store list | grep '^progress-.*\.tar\.gz$' | sort`
        total=`printf '%s\n' "$backups" | grep -c .`
        excess=$(($total - $keep))
        if [ "$excess" -gt 0 ]; then
            printf '%s\n' "$backups" | head -n "$excess" |
            while IFS= read -r old; do
                echo "removing old backup $old"
                store delete "$old"
            done
        fi
    else
        echo "could not save the backup, will retry on the next connection"
    fi
fi

rm -rf "$Work"
