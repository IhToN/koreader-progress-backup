#!/bin/sh
# Builds KoboRoot.tgz, the package to copy to the .kobo directory of the device.
# Only files are listed, so that no directory of the device is touched.

(cd src && find etc usr mnt -type f ! -name '.DS_Store' ! -name '._*' | sort) > /tmp/koreader-progress-backup.files
# the files belong to root on the device (GNU tar and BSD tar name the options differently)
if tar --version | grep -q GNU; then
    owner="--owner=0 --group=0"
else
    owner="--uid 0 --gid 0 --uname root --gname root --no-xattrs"
fi
COPYFILE_DISABLE=1 tar $owner -czf KoboRoot.tgz -C src -T /tmp/koreader-progress-backup.files
rm -f /tmp/koreader-progress-backup.files
tar -tzf KoboRoot.tgz
