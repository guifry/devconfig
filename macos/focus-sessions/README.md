# Focus sessions (macOS add-on)

Optional, macOS-only, **not installed by default**. Nothing in `flake.nix` or
`home.nix` references this directory, so headless servers, VPS boxes and agent
hosts never see it.

Blocks doomscrolling sites with [SelfControl](https://selfcontrolapp.com) while
keeping the dev stack (Supabase, GitHub, npm, Vercel, Google) reachable.

## Why this exists

SelfControl blocks by **IP address**: at block start it resolves every entry and
installs pf rules for the results. Addresses are shared, so one entry can take
down strangers:

```
216.150.1.193   Vercel anycast
├── sunnyleone.com   blocked by the list
└── supabase.com     killed as collateral
```

A scraped 11,922-domain blocklist made that happen constantly. This add-on splits
blocking by ownership:

| Tier | Mechanism | Use for | Collateral |
|---|---|---|---|
| 1 | SelfControl (hosts + pf addresses) | sites on dedicated networks | none, but unbreakable |
| 2 | `/etc/hosts` only, while a block runs | sites behind Cloudflare/Fastly/Akamai/Google | none, but bypassable |

Tier 2 is name-only, so shared addresses are never touched. A pf anchor blocks
encrypted-DNS endpoints (1.1.1.1, 8.8.8.8, DoT/853), which is what makes
name-only blocking hold in Chrome, Edge and Safari.

## Files

```
focus-sessions/
├── sc                     CLI: status, add, rm, apply, install, uninstall
├── sc-guard               filters tier 1, drops unsafe entries, writes the plist
├── tier1.txt              address-blocked domains        (local, not in git)
├── tier2.txt              name-blocked domains           (local, not in git)
├── protected.txt          domains that must never be collateral (local, not in git)
├── *.example.txt          templates for the three lists above
├── doh-ips.txt/ips6.txt   resolvers to wall off
├── sc-tier2-sync.sh       adds/strips tier 2 around a SelfControl block
├── sc-doh-lock.sh         builds and loads the pf anchor
├── com.guilhem.*.plist    LaunchDaemons (root)
├── install.sh             root install, idempotent
└── uninstall.sh           full removal
```

`~/.config/selfcontrol` and `~/bin/sc` are symlinks to this directory. The three
lists are gitignored on purpose: this repo is public, and a personal blocklist is
personal. On a new machine:

```sh
cp tier1.example.txt tier1.txt
cp tier2.example.txt tier2.txt
cp protected.example.txt protected.txt
```

## Setup

```sh
sudo sh ~/.config/selfcontrol/install.sh
sc status
```

Installs root copies in `/usr/local/libexec/selfcontrol`, two LaunchDaemons, and
`/etc/pf.anchors/com.guilhem.doh`. One-time; survives reboots.

## Daily use

Press Start in SelfControl. Nothing else.

```text
prerequisites   SelfControl's own blocklist = tier1.txt (sc-guard writes it)
while blocked   tier2 joined within 5 s, removed within 5 s of the block ending
at boot         doh lock re-arms, tier2 daemon starts, both idle
```

## Managing domains

```sh
sc add reddit.com        # picks the tier, explains the choice, applies
sc rm reddit.com         # removes from both tiers, applies
sc list                  # show both lists
sc status                # block state, daemon state, DoH lock
sc apply                 # after editing tier1/tier2 by hand
```

`sc add` auto-tiers: if the domain resolves into a pooled CDN it goes to tier 2
with the reason printed, otherwise tier 1.

## Caveats

- Tier 2 is name-based. It holds because the DoH endpoints are blocked; leave
  `doh-ips.txt` alone unless you know what you are doing.
- A macOS major upgrade can rewrite `/etc/pf.conf`. Run `sc apply` afterwards.
- pf rules block DoH permanently, not only during blocks. Harmless, and it means
  a block cannot be bypassed by switching resolvers.
- Uninstall before removing SelfControl, otherwise the anchor outlives its
  purpose: `sudo sh ~/.config/selfcontrol/uninstall.sh`.

## Teardown

```sh
sudo sh ~/.config/selfcontrol/uninstall.sh
```

Removes daemons, `/usr/local/libexec/selfcontrol`, the pf anchor, its
`pf.conf` lines, and the tier-2 section of `/etc/hosts`.
