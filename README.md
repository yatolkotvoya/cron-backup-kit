# cron-backup-kit

Cron-friendly backup wrapper for small directories. It keeps one lock, writes timestamped `tar.gz` snapshots, and prunes older archives by count. The script is plain bash and reads a single TOML file.

## What it does

- Creates `destination_dir` when it is missing.
- Takes `lock_dir` with an atomic `mkdir`; a stale pid is cleared before retrying.
- Archives `source_dir` with `tar -czf`.
- Keeps the newest `retention_count` snapshots matching `archive_prefix-*.tar.gz`.
- Supports `--dry-run` to print the archive path without writing.

## Usage

```sh
bin/cron-backup --config conf/backup.toml
```

Cron example:

```cron
17 3 * * * /opt/cron-backup/bin/cron-backup --config /opt/cron-backup/conf/backup.toml >> /var/log/cron-backup.log 2>&1
```

Edit `conf/backup.toml` first; the sample uses absolute paths.

## Config keys

`source_dir`, `destination_dir`, `archive_prefix`, `retention_count`, `lock_dir`. Unknown keys stop the run.

## Edge cases

- A live lock pid blocks the run and exits non-zero.
- A missing source directory fails before any archive is created.
- Retention counts only files that match the configured prefix.
- The lock is removed on `EXIT`, `INT`, and `TERM`.

## Tests

```sh
tests/run-tests.sh
```
