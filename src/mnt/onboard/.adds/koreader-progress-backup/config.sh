# Paths and helpers shared by the scripts. Sourced, not run.

Home=$(dirname "$0")

if [ -n "$KPB_TEST_ROOT" ]; then
    # running on a computer (see local_test.sh)
    Platform=PC
    Root="$KPB_TEST_ROOT"
else
    Platform=Kobo
    Root=/mnt/onboard
fi

Data="$Root/.adds/koreader-progress-backup"
UserConfig="$Data/config"
State="$Data/state"
Dt="date +%Y-%m-%d_%H:%M:%S"
DeviceId=`cut -d, -f1 "$Root/.kobo/version" 2>/dev/null`

# is the user storage still there? It goes away when the device is connected
# to a computer, and writing then would fill the system partition.
storageMounted() {
    [ "$Platform" != "Kobo" ] || grep -q ' /mnt/onboard ' /proc/mounts
}

readSetting() {
    grep "^$1=" "$UserConfig" 2>/dev/null | tail -n 1 | sed -e 's/^[^=]*=//' -e 's/[[:space:]]*$//'
}
