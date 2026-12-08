#!/bin/sh
set -eu

[ "$(id -u)" = 0 ] || { echo "run me with sudo" >&2; exit 1; }

SRC=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
DST=/usr/local/libexec/selfcontrol

for f in tier1.txt tier2.txt protected.txt; do
  [ -f "$SRC/$f" ] || { echo "missing $f — copy $f.example.txt to $f first" >&2; exit 1; }
done

mkdir -p "$DST"
chown root:wheel "$DST"

for f in sc-tier2-sync.sh tier2.txt sc-doh-lock.sh doh-ips.txt doh-ips6.txt; do
  install -o root -g wheel -m 644 "$SRC/$f" "$DST/$f"
done
chmod 755 "$DST"/sc-*.sh

for p in com.guilhem.sc-tier2.plist com.guilhem.doh-lock.plist; do
  install -o root -g wheel -m 644 "$SRC/$p" "/Library/LaunchDaemons/$p"
done

for l in com.guilhem.doh-lock com.guilhem.sc-tier2; do
  launchctl bootout "system/$l" 2>/dev/null || true
done

launchctl bootstrap system /Library/LaunchDaemons/com.guilhem.doh-lock.plist
launchctl bootstrap system /Library/LaunchDaemons/com.guilhem.sc-tier2.plist

sh "$DST/sc-doh-lock.sh"

echo "installed"
echo "anchor:  $(grep -c '^block' /etc/pf.anchors/com.guilhem.doh) rules"
echo "tier2:   $(grep -c SC-TIER2 /etc/hosts) marker(s)"
