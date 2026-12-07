# KOReader progress backup

A plugin for Kobo e-readers that backs up the reading progress of
[KOReader](https://github.com/koreader/koreader) to Google Drive (or to a
directory), and restores it when it goes missing.

KOReader keeps the progress, bookmarks and settings of each book in a `.sdr`
directory. These get lost when a book is deleted and downloaded again, when
the storage is corrupted, or when the device is reset.

It works on its own, and is a good companion to
[KoboCloud](https://github.com/fsantini/KoboCloud), which downloads the books.

The progress of Kobo's built-in reader is not backed up.

## How it works

Each time the device connects to the Wi-Fi:

- A `.sdr` directory that is missing is restored from the last backup, as long
  as its book is on the device. Existing progress is never overwritten.
- A backup is made if the progress changed since the last one.
- The progress of a book that was removed stays in the backups, and is
  restored when the book comes back.
- On a new or reset device, the last backup of the user is fetched and restored.

All the `.sdr` directories of the user storage are backed up, wherever the
books are, as well as the ones KOReader keeps in its own directory.

## Installation

- Connect the Kobo to a computer.
- Download `KoboRoot.tgz` from the [latest release](https://github.com/IhToN/koreader-progress-backup/releases/latest) and copy it to the `.kobo` directory of the device.
- Eject and unplug the device, and wait for the update to finish.
- Connect the device to the Wi-Fi once, then to the computer again: the file
  `.adds/koreader-progress-backup/config` is now there. Edit it (see below).

The plugin lives in `.adds/koreader-progress-backup` on the user storage. Only
a udev rule and a launcher of a few lines go to the system partition.

## Configuration

In the file `.adds/koreader-progress-backup/config`:

```
BACKUP=gdrive
USER=myname
```

- `BACKUP` selects where the backups go: `gdrive` for Google Drive (see
  below), or `local:<directory>` for a directory on the device.
- `USER` (optional) is the name of the folder the backups are stored in.
  Give each device its own name when several share the same destination.
  It defaults to the serial number of the device.
- `KEEP` (optional) is the number of backups to keep. It defaults to 10.

### Google Drive

The backups go to the folder `KOReader-progress/<user>` of a Google account.
The plugin can only access the files it created itself.

Once, in the [Google Cloud console](https://console.cloud.google.com/):

- Create a project and enable the Google Drive API.
- Configure the OAuth consent screen. Choose the audience "Internal" if the
  account belongs to a Google Workspace organization. With "External", publish
  the app, otherwise the authorization expires after 7 days.
- Create an OAuth client ID of type "TVs and Limited Input devices", and note
  its client ID and client secret.

For each device, on a computer:

- Run `./gdrive_authorize.sh <client id> <client secret>` and follow the
  instructions.
- Copy the resulting `gdrive_token` file to the
  `.adds/koreader-progress-backup` directory of the device.

The `gdrive_token` file gives access to the backups: keep it private.

## Troubleshooting

The log of the last run is in `.adds/koreader-progress-backup/backup.log`.

A run needs the device to stay on the Wi-Fi and unplugged for about a minute.

## Uninstallation

- Remove the `#` in front of `UNINSTALL` in the config file.
- Connect the device to the Wi-Fi, then restart it.
- Delete the `.adds/koreader-progress-backup` directory.

## Building and testing

- `./make.sh` builds `KoboRoot.tgz`.
- `./local_test.sh` runs the tests on a computer.

## Acknowledgment

Based on [KoboCloud](https://github.com/fsantini/KoboCloud) by Francesco
Santini, which also provides the bundled curl (built by NiLuJe) and
certificate bundle.
