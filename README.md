# containerised-rsnapshot

A small Alpine-based container that runs [rsnapshot](https://rsnapshot.org/) on a cron schedule.
It snapshots everything in `/in` to `/out/snapshots/`, using hardlinks so unchanged files take no extra space.

It is built to let a backup HDD spin down: nothing touches `/out` between runs.

## Usage

The container works with two mounts:

- **`/in`: what gets backed up.** Mount the directory you want to protect here. In the example below that's `./files`, next to your `docker-compose.yml`. It's mounted read-only: the container only reads from it.
- **`/out`: where the backups go.** Mount your backup disk here. In the example that's `/hdd/files`. Snapshots end up in `/hdd/files/snapshots/`, next to `cooldown.txt` (last run time) and a lockfile that only exists during a run.

So with this example, `./files` is backed up to `/hdd/files/snapshots/`. Put `/out` on a different physical disk than `/in`, otherwise a disk failure takes out both.

```yaml
services:
  rsnapshot:
    container_name: rsnapshot
    image: makertim/rsnapshot
    volumes:
      - ./files:/in:ro        # source, read-only
      - /hdd/files:/out       # backup disk, snapshots end up in /out/snapshots
    environment:
      TZ: Europe/Amsterdam    # cron times below are in this timezone
    stop_grace_period: 30s    # give a running rsnapshot time to clean up on stop
    restart: always
```

## Schedule and retention

Larger intervals run before smaller ones, as the rsnapshot docs recommend.
Only `daily` runs rsync; the others just rotate existing snapshots.

| time  | when                                  | level   | kept |
|-------|---------------------------------------|---------|------|
| 00:00 | 1 January                             | yearly  | 1    |
| 00:10 | 1st of the month                      | monthly | 12   |
| 00:20 | day 1, 8, 15, 22 and 29 of the month  | weekly  | 4    |
| 00:30 | every day                             | daily   | 7    |

The schedule lives in `src/crontab.sh`, retention in `src/rsnapshot.conf`.

## Behaviour

- **Startup:** the config is checked with `rsnapshot configtest`. If that fails the container exits; with `restart: always` you'll see it restarting and `docker logs rsnapshot` tells you why.
- **First run:** if `/out/snapshots/daily.0` doesn't exist yet, a daily snapshot is made right away. Restarts after that don't create extra snapshots.
- **Disk wake-up:** before each run `src/wakeup.sh` touches `/out` so the disk spins up; afterwards `src/cooldown.sh` writes a timestamp to `/out/cooldown.txt`.
- **Stopping:** `tini` runs as PID 1 and forwards `SIGTERM` to crond and any running rsnapshot, so `docker stop` is fast and rsnapshot can remove its lockfile. An interrupted backup is not resumed; the next daily makes a fresh one.
- **Logs:** cron and rsnapshot output goes to `docker logs rsnapshot`.

## Restoring

Every snapshot is a full, browsable copy of `/in`. On the host (with the compose example above) it lives at:

```
/hdd/files/snapshots/<level>.<n>/localhost/
```

`daily.0` is the newest, `daily.6` the oldest daily, then `weekly.0..3`, `monthly.0..11` and `yearly.0`.
Restore from the host, not from inside the container: `/in` is mounted read-only there.

To see which snapshot is from when:

```sh
ls -l --time-style=long-iso /hdd/files/snapshots/
```

### Single file or directory

Find the version you want, then copy it back with `cp -a` to keep permissions and timestamps:

```sh
# every version of a file across all snapshots
ls -l /hdd/files/snapshots/*/localhost/path/to/file.txt

# restore one file
sudo cp -a /hdd/files/snapshots/daily.2/localhost/path/to/file.txt ./files/path/to/file.txt

# restore a directory
sudo cp -a /hdd/files/snapshots/daily.2/localhost/path/to/dir/. ./files/path/to/dir/
```

### Full restore

This makes `./files` an exact copy of the snapshot. Files created after that snapshot are **deleted**.

```sh
# 1. stop the container so no backup runs during the restore
docker compose stop rsnapshot

# 2. dry run first: shows what would change, touches nothing
sudo rsync -aH --delete --dry-run --itemize-changes \
  /hdd/files/snapshots/daily.0/localhost/ ./files/

# 3. the real restore (mind the trailing slashes)
sudo rsync -aH --delete \
  /hdd/files/snapshots/daily.0/localhost/ ./files/

# 4. start it again
docker compose start rsnapshot
```

Leave out `--delete` if you want to restore everything but keep files that are newer than the snapshot.

## Building

```sh
docker build -t makertim/rsnapshot .
```

Quick checks after starting it:

```sh
docker exec rsnapshot date        # should show CET/CEST
time docker stop rsnapshot        # should take well under 10 seconds
ls /hdd/files/snapshots           # daily.0, daily.1, ...
```
