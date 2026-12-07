#!/bin/sh
# Backend that stores the backups in Google Drive:
#   BACKUP=gdrive
#   BACKUP=gdrive:<id of the Drive folder to create the backups in>
# The backups of each user go to the Drive folder KOReader-progress/<user>/
#
# It needs the file gdrive_token next to the config file. Create it with
# gdrive_authorize.sh (see the README). The file is never written to the log.
# See backup.sh for the commands.

target="$1"
user="$2"
command="$3"

. "$(dirname "$0")/config.sh"

TokenFile="$Data/gdrive_token"
FolderCache="$State/gdrive_folder_$user"
Api="https://www.googleapis.com/drive/v3/files"
Upload="https://www.googleapis.com/upload/drive/v3/files"
FolderType="application/vnd.google-apps.folder"
Tmp="/tmp/koreader-progress-gdrive.$$"

# the certificates are checked: these requests carry the credentials of the Google account
if [ "$Platform" = "Kobo" ]; then
    request() { "$Home/curl" --cacert "$Home/ca-bundle.crt" --silent --fail --connect-timeout 20 --max-time 300 "$@"; }
else
    request() { curl --silent --fail --connect-timeout 20 --max-time 300 "$@"; }
fi

fail() {
    echo "Google Drive: $1" >&2
    rm -f "$Tmp" "$Tmp".*
    exit 1
}

tokenSetting() {
    grep "^$1=" "$TokenFile" | tail -n 1 | sed -e 's/^[^=]*=//' -e 's/[[:space:]]*$//'
}

# print the values of the string field $1 of the JSON read from stdin, one per line
jsonValues() {
    tr ',{}[]' '\n\n\n\n\n' | sed -n 's/^[[:space:]]*"'"$1"'"[[:space:]]*:[[:space:]]*"\(.*\)"[[:space:]]*$/\1/p'
}

authorize() {
    [ -f "$TokenFile" ] || fail "$TokenFile not found, create it with gdrive_authorize.sh"
    clientId=`tokenSetting client_id`
    clientSecret=`tokenSetting client_secret`
    refreshToken=`tokenSetting refresh_token`
    if [ -z "$clientId" ] || [ -z "$refreshToken" ]; then
        fail "$TokenFile is incomplete, create it again with gdrive_authorize.sh"
    fi
    accessToken=`request https://oauth2.googleapis.com/token \
        --data-urlencode "client_id=$clientId" \
        --data-urlencode "client_secret=$clientSecret" \
        --data-urlencode "refresh_token=$refreshToken" \
        --data-urlencode "grant_type=refresh_token" | jsonValues access_token | head -n 1`
    [ -n "$accessToken" ] || fail "could not sign in (no connection, or the authorization was revoked)"
}

drive() {
    request -H "Authorization: Bearer $accessToken" "$@"
}

# print the ids of the files named $1 in the folder $2 ($3: an extra condition)
findIds() {
    drive -G "$Api" \
        --data-urlencode "q=name = '$1' and '$2' in parents and trashed = false$3" \
        --data-urlencode "fields=files(id)" | jsonValues id
}

# print the id of the folder named $1 in the folder $2, creating it if needed
folderId() {
    found=`findIds "$1" "$2" " and mimeType = '$FolderType'"` || return 1
    found=`printf '%s\n' "$found" | head -n 1`
    if [ -z "$found" ]; then
        found=`drive "$Api?fields=id" -H "Content-Type: application/json" \
            --data "{\"name\": \"$1\", \"mimeType\": \"$FolderType\", \"parents\": [\"$2\"]}" | jsonValues id | head -n 1`
    fi
    [ -n "$found" ] || return 1
    echo "$found"
}

# set $userFolder to the id of KOReader-progress/<user>
openUserFolder() {
    if [ -s "$FolderCache" ]; then
        userFolder=`cat "$FolderCache"`
        return
    fi
    parent="$target"
    [ -n "$parent" ] || parent=root
    mainFolder=`folderId "KOReader-progress" "$parent"` || fail "could not open the folder KOReader-progress"
    userFolder=`folderId "$user" "$mainFolder"` || fail "could not open the folder of $user"
    mkdir -p "`dirname "$FolderCache"`"
    echo "$userFolder" > "$FolderCache"
}

authorize
openUserFolder

case "$command" in
    put)
        boundary="koreader_progress_$$"
        printf -- '--%s\r\nContent-Type: application/json; charset=UTF-8\r\n\r\n{"name": "%s", "parents": ["%s"]}\r\n--%s\r\nContent-Type: application/gzip\r\n\r\n' \
            "$boundary" "$5" "$userFolder" "$boundary" > "$Tmp.body"
        cat "$4" >> "$Tmp.body"
        printf '\r\n--%s--\r\n' "$boundary" >> "$Tmp.body"
        created=`drive "$Upload?uploadType=multipart&fields=id" \
            -H "Content-Type: multipart/related; boundary=$boundary" \
            --data-binary "@$Tmp.body" | jsonValues id | head -n 1`
        rm -f "$Tmp.body"
        if [ -z "$created" ]; then
            # the folder may have been removed from Drive: look for it again next time
            rm -f "$FolderCache"
            fail "could not upload $5"
        fi
        ;;
    get)
        id=`findIds "$4" "$userFolder" | head -n 1`
        [ -n "$id" ] || fail "$4 not found"
        drive "$Api/$id?alt=media" -o "$5" || fail "could not download $4"
        ;;
    list)
        drive -G "$Api" \
            --data-urlencode "q='$userFolder' in parents and trashed = false" \
            --data-urlencode "fields=files(name)" \
            --data-urlencode "orderBy=name" \
            --data-urlencode "pageSize=1000" > "$Tmp.list"
        if [ $? -ne 0 ]; then
            rm -f "$FolderCache"
            fail "could not list the backups"
        fi
        jsonValues name < "$Tmp.list"
        rm -f "$Tmp.list"
        ;;
    delete)
        findIds "$4" "$userFolder" |
        while read id; do
            drive -X DELETE "$Api/$id" || echo "Google Drive: could not delete $4" >&2
        done
        ;;
    *)
        fail "unknown command '$command'"
        ;;
esac
