#!/usr/bin/env bash
# Shared helpers for the cron backup entrypoint.

SOURCE_DIR=""
DEST_DIR=""
ARCHIVE_PREFIX="snapshot"
RETENTION_COUNT=7
LOCK_DIR=""

log() {
  printf '[cron-backup] %s\n' "$*" >&2
}

die() {
  printf '[cron-backup] error: %s\n' "$*" >&2
  exit 1
}

trim() {
  local value=$1
  value=${value#"${value%%[![:space:]]*}"}
  value=${value%"${value##*[![:space:]]}"}
  printf '%s' "$value"
}

load_config() {
  local file=$1
  local line key value
  [ -r "$file" ] || die "cannot read config: $file"
  while IFS= read -r line || [ -n "$line" ]; do
    line=${line%%#*}
    line=$(trim "$line")
    [ -z "$line" ] && continue
    case "$line" in
      *=*) ;;
      *) die "invalid config line: $line" ;;
    esac
    key=$(trim "${line%%=*}")
    value=$(trim "${line#*=}")
    value=${value%\"}
    value=${value#\"}
    case "$key" in
      source_dir) SOURCE_DIR=$value ;;
      destination_dir) DEST_DIR=$value ;;
      archive_prefix) ARCHIVE_PREFIX=$value ;;
      retention_count) RETENTION_COUNT=$value ;;
      lock_dir) LOCK_DIR=$value ;;
      *) die "unknown config key: $key" ;;
    esac
  done < "$file"
}

validate_config() {
  [ -n "$SOURCE_DIR" ] || die "source_dir is required"
  [ -n "$DEST_DIR" ] || die "destination_dir is required"
  [ -n "$LOCK_DIR" ] || die "lock_dir is required"
  [ -d "$SOURCE_DIR" ] || die "source_dir does not exist: $SOURCE_DIR"
  case "$ARCHIVE_PREFIX" in
    ''|*[!A-Za-z0-9._-]*) die "archive_prefix contains unsupported characters" ;;
  esac
  case "$RETENTION_COUNT" in
    ''|*[!0-9]*) die "retention_count must be a positive integer" ;;
  esac
  [ "$RETENTION_COUNT" -gt 0 ] || die "retention_count must be greater than zero"
}

acquire_lock() {
  local pid_file="$LOCK_DIR/pid"
  local holder=""
  mkdir -p -- "$(dirname -- "$LOCK_DIR")"
  if [ -d "$LOCK_DIR" ]; then
    if [ -r "$pid_file" ]; then
      holder=$(cat -- "$pid_file")
    fi
    if [ -n "$holder" ] && kill -0 "$holder" 2>/dev/null; then
      die "backup already running with pid $holder"
    fi
    log "removing stale lock $LOCK_DIR"
    rm -rf -- "$LOCK_DIR"
  fi
  mkdir -- "$LOCK_DIR" || die "could not create lock: $LOCK_DIR"
  printf '%s\n' "$$" > "$pid_file"
}

release_lock() {
  if [ -d "$LOCK_DIR" ]; then
    rm -rf -- "$LOCK_DIR"
  fi
}

ensure_destination() {
  mkdir -p -- "$DEST_DIR" || die "could not create destination: $DEST_DIR"
}

prune_archives() {
  local files=()
  local file
  local count=0
  local remove_count=0
  local i
  while IFS= read -r file; do
    files+=("$file")
  done < <(find "$DEST_DIR" -maxdepth 1 -type f -name "${ARCHIVE_PREFIX}-*.tar.gz" -print | sort)
  count=${#files[@]}
  if [ "$count" -le "$RETENTION_COUNT" ]; then
    log "retention: keeping $count of $RETENTION_COUNT"
    return 0
  fi
  remove_count=$((count - RETENTION_COUNT))
  for ((i = 0; i < remove_count; i++)); do
    log "pruning ${files[$i]}"
    rm -f -- "${files[$i]}"
  done
}

run_backup() {
  local dry_run=$1
  local stamp archive
  ensure_destination
  stamp=$(date -u +%Y%m%dT%H%M%SZ)
  archive="$DEST_DIR/${ARCHIVE_PREFIX}-${stamp}-$$.tar.gz"
  if [ "$dry_run" -eq 1 ]; then
    log "dry run: would create $archive"
    return 0
  fi
  log "creating $archive"
  tar -czf "$archive" -C "$SOURCE_DIR" . || die "tar failed"
  prune_archives
}
