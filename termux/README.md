# Termux

Scripts for pulling photos and videos off an Android phone over SSH (Termux), then sorting them
into `/srv/Bilder` with Rapid Photo Downloader.

## Scripts

| Script | Runs on | Purpose |
|--------|---------|---------|
| `serve` | PC | Serves this repo over HTTP so the phone can `curl` `setup` |
| `setup` | Phone (Termux) | Installs openssh/rsync, sets a password, starts `sshd` on port 8022 |
| `fetch-images-and-videos` | PC | rsyncs `dcim` and `pictures` from a phone to `/srv/<host>/storage` |
| `sort-images-and-videos` | PC | Imports `/srv/<host>/storage` into `/srv/Bilder/<year>/...` via RPD |

Every script prints its usage with `-h`/`--help` and does nothing else.

## Several phones

Each phone is one `Host` entry in `~/.ssh/config` (e.g. `termux` and `termux.a`). Pass that name
as the first argument to `fetch-images-and-videos` and `sort-images-and-videos`; it defaults to
`$TERMUX_SSH_TARGET`, then `termux`. Each phone gets its own staging directory
`/srv/<host>/storage`, so files with the same name on two phones never overwrite each other.
`/srv/Bilder` is shared.

## First-time setup

1. On the PC: `termux/serve` (`-p PORT` for another port) and note the printed URL. It needs the `webrick` gem; if it fails
   with `cannot load such file -- webrick`, run `bundle install` in the repo root first.
   Without Ruby, `python3 -m http.server 8000` in the repo root serves the same file.
2. In Termux on the phone: `curl http://PC_IP:8000/termux/setup | bash`.
   Grant the storage permission when `termux-setup-storage` asks.
3. Add the printed snippet to `~/.ssh/config` on the PC:

   ```
   Host termux
       HostName <phone IP>
       User <termux user>
       Port 8022
   ```

4. Copy your key so the fetch can run non-interactively: `ssh-copy-id termux`.

## Fetching images (routine)

1. On the phone, open Termux and start the SSH daemon (it does not survive a Termux restart):

   ```bash
   sshd
   ```

   Keep the phone on the same Wi-Fi as the PC. Check its IP with `ifconfig wlan0`; if it changed,
   update `HostName` in `~/.ssh/config`.

2. On the PC, check the connection: `ssh termux true`.

3. Fetch:

   ```bash
   termux/fetch-images-and-videos            # phone "termux"
   termux/fetch-images-and-videos termux.a   # another phone
   ```

   This mirrors `~/storage/dcim` and `~/storage/pictures` into `/srv/<host>/storage/{dcim,pictures}`.
   After every copy succeeded, it offers to delete media older than 365 days **on the phone**
   (default: no). Only files that exist in `/srv/<host>/storage` with the same size are deleted;
   the prompt shows how many, and old files without a matching copy are kept. With `--quiet` or
   without a terminal it never deletes.

4. Sort into the archive:

   ```bash
   termux/sort-images-and-videos             # or: termux/sort-images-and-videos termux.a
   ```

   Rapid Photo Downloader opens, imports into `/srv/Bilder`, and the script then offers to open
   gThumb on the current year. RPD remembers what it already imported and skips those files.

## Environment variables

| Variable | Default | Used by |
|----------|---------|---------|
| `TERMUX_SSH_TARGET` | `termux` | fetch, sort (when no HOST argument is given) |
| `TERMUX_STORAGE_DEST` | `/srv/<host>/storage` | fetch (destination), sort (source), see below |
| `TERMUX_RETENTION_DAYS` | `365` | fetch (remote deletion age) |
| `TERMUX_SORT_DEST` | `/srv/Bilder` | sort |
| `RAPID_PHOTO_DOWNLOADER_BIN` | `rapid-photo-downloader` | sort |

`TERMUX_STORAGE_DEST` replaces the per-host directory for **every** phone. Set it for a single
call only; exported globally (e.g. in `~/.zshrc`) it stages all phones into one directory again,
where same-named files overwrite each other.

`fetch-images-and-videos --quiet` suppresses output and never deletes, so it is safe for cron.

## Troubleshooting

- **`Unable to reach SSH host 'termux'`**: `sshd` is not running on the phone, the IP changed, or
  the phone is on another network.
- **`sshd: command not found` in Termux**: openssh is not installed (e.g. after a Termux
  reinstall); run `pkg install openssh`, or rerun `setup`.
- **`total size is 0`, folders copied but no files**: Android hides media from Termux. Grant
  Termux the photos/videos (or "All files") permission in Android's app settings, or run
  `termux-setup-storage` again. Check with `ssh termux find -L storage/dcim -type f | head`.
- **Permission denied on `storage/`**: run `termux-setup-storage` again in Termux and allow access.
- **Password prompts**: the key is not installed; run `ssh-copy-id termux`.
- **`Too many authentication failures`**: ssh offers every agent key before the password and
  the phone's `sshd` gives up after 6 tries. Log in with
  `ssh -o PubkeyAuthentication=no termux`, install one key with
  `ssh-copy-id -i ~/.ssh/<key>.pub -o PubkeyAuthentication=no termux`, then set
  `IdentityFile ~/.ssh/<key>` and `IdentitiesOnly yes` in the `Host termux` block.
