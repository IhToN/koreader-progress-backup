#!/bin/sh
# Backend that stores the backups in a local directory:
#   BACKUP=local:/path/to/directory
# The backups of each user go to <directory>/KOReader-progress/<user>/
# See backup.sh for the commands.

target="$1"
user="$2"
command="$3"

if [ -z "$target" ]; then
    echo "the local backend needs a directory (BACKUP=local:/path)" >&2
    exit 1
fi

dir="$target/KOReader-progress/$user"

case "$command" in
    put)
        mkdir -p "$dir" && cp "$4" "$dir/$5.part" && mv "$dir/$5.part" "$dir/$5"
        ;;
    get)
        cp "$dir/$4" "$5"
        ;;
    list)
        # an empty list when there is no backup yet, an error when the directory cannot exist
        mkdir -p "$dir" 2>/dev/null || exit 1
        ls "$dir"
        ;;
    delete)
        rm -f "$dir/$4"
        ;;
    *)
        echo "unknown command '$command'" >&2
        exit 1
        ;;
esac
