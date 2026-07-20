#!/usr/bin/env bash
set -euo pipefail

ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
TMP=$(mktemp -d)
trap 'rm -rf -- "$TMP"' EXIT

fail() {
  printf 'not ok: %s\n' "$*" >&2
  exit 1
}

pass() {
  printf 'ok: %s\n' "$*"
}

make_config() {
  local retention=$1
  local cfg=$TMP/backup.toml
  cat > "$cfg" <<EOF
source_dir = "$TMP/source"
destination_dir = "$TMP/dest"
archive_prefix = "snap"
retention_count = $retention
lock_dir = "$TMP/lock"
EOF
  printf '%s' "$cfg"
}

mkdir -p "$TMP/source"
printf 'alpha\n' > "$TMP/source/a.txt"
printf 'beta\n' > "$TMP/source/b.txt"

cfg=$(make_config 2)

"$ROOT/bin/cron-backup" --config "$cfg" --dry-run >/dev/null 2>&1
if find "$TMP/dest" -maxdepth 1 -name 'snap-*.tar.gz' -print -quit 2>/dev/null | grep -q .; then
  fail "dry run wrote an archive"
fi
pass "dry run leaves destination empty"

"$ROOT/bin/cron-backup" --config "$cfg" >/dev/null 2>&1
count=$(find "$TMP/dest" -maxdepth 1 -type f -name 'snap-*.tar.gz' | wc -l | tr -d ' ')
[ "$count" -eq 1 ] || fail "expected one archive, got $count"
pass "first run creates one archive"

"$ROOT/bin/cron-backup" --config "$cfg" >/dev/null 2>&1
"$ROOT/bin/cron-backup" --config "$cfg" >/dev/null 2>&1
count=$(find "$TMP/dest" -maxdepth 1 -type f -name 'snap-*.tar.gz' | wc -l | tr -d ' ')
[ "$count" -eq 2 ] || fail "expected retention to keep two archives, got $count"
pass "retention keeps two archives"

mkdir -p "$TMP/lock"
printf '99999999\n' > "$TMP/lock/pid"
"$ROOT/bin/cron-backup" --config "$cfg" >/dev/null 2>&1
pass "stale lock is cleared"

if "$ROOT/bin/cron-backup" --config "$TMP/missing.toml" >/dev/null 2>&1; then
  fail "missing config should fail"
fi
pass "missing config fails"

printf 'all checks passed\n'
