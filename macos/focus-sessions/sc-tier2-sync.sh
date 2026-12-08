#!/bin/sh
set -eu

DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
LIST="${LIST:-$DIR/tier2.txt}"
HOSTS="${HOSTS:-/etc/hosts}"
BEGIN_SC='# BEGIN SELFCONTROL BLOCK'
BEGIN_T2='# BEGIN SC-TIER2 BLOCK'
END_T2='# END SC-TIER2 BLOCK'

[ -r "$LIST" ] || exit 0

tmp=$(mktemp "${TMPDIR:-/tmp}/hosts.XXXXXX")
trap 'rm -f "$tmp"' EXIT

awk -v b="$BEGIN_T2" -v e="$END_T2" '
  $0 == b { skip = 1; next }
  $0 == e { skip = 0; next }
  !skip
' "$HOSTS" > "$tmp.body"

{
  cat "$tmp.body"
  if grep -qF "$BEGIN_SC" "$HOSTS"; then
    printf '%s\n' "$BEGIN_T2"
    while IFS= read -r d; do
      case "$d" in ''|'#'*) continue ;; esac
      printf '0.0.0.0\t%s\n::\t%s\n0.0.0.0\twww.%s\n::\twww.%s\n' "$d" "$d" "$d" "$d"
    done < "$LIST"
    printf '%s\n' "$END_T2"
  fi
} > "$tmp"

if ! cmp -s "$tmp" "$HOSTS"; then
  cat "$tmp" > "$HOSTS"
  dscacheutil -flushcache 2>/dev/null || true
  killall -HUP mDNSResponder 2>/dev/null || true
fi
