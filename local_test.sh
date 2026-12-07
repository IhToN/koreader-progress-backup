#!/bin/sh
# Tests the plugin on a computer.
#   ./local_test.sh           uses the "local" backend, no network needed
#   ./local_test.sh gdrive    uses Google Drive (needs the file gdrive_token in
#                             /tmp/koreader-progress-backup-test, see gdrive_authorize.sh)

Src=src/mnt/onboard/.adds/koreader-progress-backup
Base=/tmp/koreader-progress-backup-test
KPB_TEST_ROOT=$Base/onboard
export KPB_TEST_ROOT
Root=$KPB_TEST_ROOT
Data=$Root/.adds/koreader-progress-backup
Remote=$Base/remote
Spec=${1:-local:$Remote}
Backend=$Src/backend_${Spec%%:*}.sh
Target=`echo "$Spec" | sed -n 's/^[^:]*://p'`
Alice=kpb-test-alice
Bob=kpb-test-bob
Sidecar="$Root/books/series/book.sdr"
Hashed="$Root/.adds/koreader/hashdocsettings/ab/abcdef.sdr"

fail() {
    echo "FAILED: $1"
    echo "--- last log"
    cat "$Data/backup.log"
    exit 1
}

backups() {
    sh $Backend "$Target" "$1" list | grep -c '^progress-.*\.tar\.gz$'
}

# remove what an earlier run left on the remote
clean() {
    sh $Backend "$Target" "$1" list | while read name; do
        sh $Backend "$Target" "$1" delete "$name"
    done
}

run() {
    sleep 1 # backup names have a resolution of one second
    sh $Src/run.sh TEST > "$Data/backup.log" 2>&1
}

setConfig() {
    printf 'BACKUP=%s\nUSER=%s\nKEEP=%s\n' "$Spec" "$1" "$2" > "$Data/config"
}

resetState() {
    rm -rf "$Data/state"
}

rm -rf "$Root" "$Remote"
mkdir -p "$Data" "$Sidecar" "$Hashed" "$Root/.kobo/x.sdr" "$Root/top.sdr"
[ ! -f "$Base/gdrive_token" ] || cp "$Base/gdrive_token" "$Data/gdrive_token"
touch "$Root/books/series/book.epub" "$Root/top.epub"
echo "page 10" > "$Sidecar/metadata.epub.lua"
echo "page 5" > "$Hashed/metadata.epub.lua"
echo "page 1" > "$Root/top.sdr/metadata.epub.lua"
echo "system" > "$Root/.kobo/x.sdr/file"
setConfig $Alice 3
sh $Backend "$Target" $Alice list > /dev/null || fail "the backend does not work"
clean $Alice
clean $Bob
resetState

echo "Nothing is done without a BACKUP setting"
rm "$Data/config"
run
[ -f "$Data/config" ] || fail "the config file was not created"
[ ! -d "$Data/state" ] || fail "something ran without settings"
setConfig $Alice 3

echo "Backup is created"
run
[ "`backups $Alice`" = 1 ] || fail "expected 1 backup, got `backups $Alice`"
gzip -dc "$Data/state/last.tar.gz" | tar -tf - > "$Base/contents"
grep -q 'onboard/top.sdr/metadata.epub.lua' "$Base/contents" || fail "sidecar in the top directory not backed up"
grep -q 'hashdocsettings/ab/abcdef.sdr/' "$Base/contents" || fail "KOReader sidecar not backed up"
! grep -q '\.kobo/' "$Base/contents" || fail "the system directory was backed up"

echo "Unchanged progress is not backed up again"
run
[ "`backups $Alice`" = 1 ] || fail "expected 1 backup, got `backups $Alice`"

echo "Changed progress is backed up"
echo "page 20" > "$Sidecar/metadata.epub.lua"
run
[ "`backups $Alice`" = 2 ] || fail "expected 2 backups, got `backups $Alice`"

echo "Missing progress is restored"
rm -rf "$Sidecar" "$Root/.adds/koreader/hashdocsettings"
run
[ "`cat "$Sidecar/metadata.epub.lua" 2>/dev/null`" = "page 20" ] || fail "sidecar not restored"
[ -f "$Hashed/metadata.epub.lua" ] || fail "KOReader sidecar not restored"
[ "`backups $Alice`" = 2 ] || fail "restore created a new backup"

echo "Existing progress is not overwritten"
echo "page 30" > "$Sidecar/metadata.epub.lua"
run
[ "`cat "$Sidecar/metadata.epub.lua"`" = "page 30" ] || fail "sidecar was overwritten"
[ "`backups $Alice`" = 3 ] || fail "expected 3 backups, got `backups $Alice`"

echo "Progress of a book that is gone is not restored"
rm -rf "$Sidecar" "$Root/books/series/book.epub"
run
[ ! -e "$Sidecar" ] || fail "sidecar restored without its book"

echo "Progress returns when the book comes back"
touch "$Root/books/series/book.epub"
run
[ "`cat "$Sidecar/metadata.epub.lua" 2>/dev/null`" = "page 30" ] || fail "sidecar not restored with its book"
[ "`backups $Alice`" = 3 ] || fail "expected 3 backups, got `backups $Alice`"

echo "Progress is restored on a reset device"
rm -rf "$Sidecar" "$Root/.adds/koreader/hashdocsettings"
resetState
run
[ "`cat "$Sidecar/metadata.epub.lua" 2>/dev/null`" = "page 30" ] || fail "sidecar not restored from the remote"
[ -f "$Hashed/metadata.epub.lua" ] || fail "KOReader sidecar not restored from the remote"

echo "KOReader's own sidecars are not restored without KOReader"
rm -rf "$Root/.adds/koreader"
run
[ ! -e "$Root/.adds/koreader" ] || fail "KOReader directory was created"
mkdir -p "$Root/.adds/koreader"
run
[ -f "$Hashed/metadata.epub.lua" ] || fail "KOReader sidecar not restored once KOReader is back"

echo "Old backups are removed"
for page in 40 50 60; do
    echo "page $page" > "$Sidecar/metadata.epub.lua"
    run
done
[ "`backups $Alice`" = 3 ] || fail "expected 3 backups, got `backups $Alice`"

echo "Each user has its own backups"
setConfig $Bob 3
resetState
echo "page 99" > "$Sidecar/metadata.epub.lua"
run
[ "`backups $Bob`" = 1 ] || fail "expected 1 backup for bob, got `backups $Bob`"
[ "`backups $Alice`" = 3 ] || fail "the backups of alice changed"
[ "`cat "$Sidecar/metadata.epub.lua"`" = "page 99" ] || fail "progress of bob was overwritten"

echo "Nothing is backed up on a reset device when the remote cannot be reached"
resetState
printf 'BACKUP=local:/dev/null/unreachable\nUSER=%s\n' $Alice > "$Data/config"
echo "page 100" > "$Sidecar/metadata.epub.lua"
run
grep -q "cannot be reached" "$Data/backup.log" || fail "a backup was attempted without the remote"
[ ! -f "$Data/state/last.md5" ] || fail "a backup was recorded without the remote"

echo "A second run does not start while one is in progress"
mkdir /tmp/koreader-progress-backup.lock
run
rmdir /tmp/koreader-progress-backup.lock
grep -q "another run is in progress" "$Data/backup.log" || fail "two runs at the same time"

setConfig $Alice 3
clean $Alice
clean $Bob
echo "All tests passed"
exit 0
