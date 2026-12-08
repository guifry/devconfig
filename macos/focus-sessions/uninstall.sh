#!/bin/sh
set -eu

[ "$(id -u)" = 0 ] || { echo "run me with sudo" >&2; exit 1; }

for l in com.guilhem.doh-lock com.guilhem.sc-tier2; do
  launchctl bootout "system/$l" 2>/dev/null || true
  rm -f "/Library/LaunchDaemons/$l.plist"
done

rm -rf /usr/local/libexec/selfcontrol
rm -f /etc/pf.anchors/com.guilhem.doh

if grep -q 'com.guilhem.doh' /etc/pf.conf 2>/dev/null; then
  sed -i '' '/com.guilhem.doh/d' /etc/pf.conf
  pfctl -f /etc/pf.conf
fi

sed -i '' '/BEGIN SC-TIER2 BLOCK/,/END SC-TIER2 BLOCK/d' /etc/hosts
dscacheutil -flushcache
killall -HUP mDNSResponder 2>/dev/null || true

echo "uninstalled"
