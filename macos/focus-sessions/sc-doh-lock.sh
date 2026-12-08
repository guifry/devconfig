#!/bin/sh
set -eu

DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
V4="${V4:-$DIR/doh-ips.txt}"
V6="${V6:-$DIR/doh-ips6.txt}"
ANCHOR="${ANCHOR:-/etc/pf.anchors/com.guilhem.doh}"
PFCONF="${PFCONF:-/etc/pf.conf}"

[ -r "$V4" ] || exit 0

list() {
  tr '\n' ' ' < "$1" | sed 's/ $//; s/ /, /g'
}

tmp=$(mktemp "${TMPDIR:-/tmp}/doh.XXXXXX")
trap 'rm -f "$tmp"' EXIT

{
  printf '# com.guilhem.doh — encrypting DNS is not allowed here\n'
  if [ -s "$V4" ]; then
    printf 'block return out quick inet proto tcp from any to { %s } port { 443, 853 }\n' "$(list "$V4")"
    printf 'block return out quick inet proto udp from any to { %s } port { 443, 853 }\n' "$(list "$V4")"
  fi
  if [ -s "$V6" ]; then
    printf 'block return out quick inet6 proto tcp from any to { %s } port { 443, 853 }\n' "$(list "$V6")"
    printf 'block return out quick inet6 proto udp from any to { %s } port { 443, 853 }\n' "$(list "$V6")"
  fi
  printf 'block return out quick proto tcp from any to any port 853\n'
  printf 'block return out quick proto udp from any to any port 853\n'
} > "$tmp"

changed=0
if ! cmp -s "$tmp" "$ANCHOR" 2>/dev/null; then
  cat "$tmp" > "$ANCHOR"
  changed=1
fi

if ! grep -q 'anchor "com.guilhem.doh"' "$PFCONF"; then
  printf '\nanchor "com.guilhem.doh"\nload anchor "com.guilhem.doh" from "%s"\n' "$ANCHOR" >> "$PFCONF"
  changed=1
fi

[ "${NO_RELOAD:-0}" = 1 ] && exit 0

loaded=0
if /sbin/pfctl -sA 2>/dev/null | grep -q 'com.guilhem.doh'; then
  loaded=1
fi

if [ "$changed" = 1 ] || [ "$loaded" = 0 ]; then
  /sbin/pfctl -f "$PFCONF"
fi

if ! /sbin/pfctl -s info 2>/dev/null | grep -q 'Status: Enabled'; then
  /sbin/pfctl -E >/dev/null 2>&1 || true
fi
