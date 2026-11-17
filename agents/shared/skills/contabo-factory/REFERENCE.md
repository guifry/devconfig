# Contabo factory — reference

Last built: 2026-11-07. Verify live state before changing anything.

## What it is

An always-on Linux box for coding agents, Orca, Docker and devconfig. The Mac is the client; this VM is the factory. It is not a laptop and it is not backed up by magic — code belongs on GitHub, config belongs in devconfig, Orca state belongs in `~/.orca`, Hermes state in `~/.hermes`.

## Provider and tier

- Contabo **Cloud VPS 8**, monthly, no term.
- 8 vCPU, 24 GB RAM, 300 GB disk (290 GiB usable).
- Ubuntu **24.04.5 LTS**, kernel 6.8.0-147-generic.
- Location: see the Contabo control panel for this VPS.
- OS hostname: `vmi3733743`.
- Tailscale name: `contabo-factory`.
- 4 GB swap at `/swapfile`; timezone `Europe/London`.

## Network

| | |
|---|---|
| Public IPv4 | `5.253.235.125` |
| Public IPv6 | `2a02:c207:2373:3743::1` |
| Tailnet IPv4 | `100.109.251.16` |
| Tailnet IPv6 | `fd7a:115c:a1e0::b22a:fb11` |
| Tailscale | 1.104.5, MagicDNS short name `contabo-factory` (full domain in the admin console) |
| Tailscale SSH | **disabled** (`tailscale up --ssh=false`) so port 22 over the tailnet reaches OpenSSH |
| IPv6 | global address, default route via `fe80::1` in `/etc/netplan/50-cloud-init.yaml`; verified with `ping6` and `curl -6` |
| DNS | Contabo `195.179.224.53` / `209.126.15.53`, fallback `1.1.1.1` / `9.9.9.9` in the same netplan file |

Tailnet owner account is in the password manager. Do not publish it here.

## Access from the Mac

Key: `~/.ssh/contabo_agent` (ed25519, no passphrase). Back it up.

`~/.ssh/config`:

```
Host contabo
  HostName 5.253.235.125
  User dev
  IdentityFile ~/.ssh/contabo_agent

Host contabo-ts
  HostName 100.109.251.16
  User dev
  IdentityFile ~/.ssh/contabo_agent
```

- `contabo` is the public route. **Dead while UFW is active.** Kept as documentation and as a break-glass reference.
- `contabo-ts` is the working route.
- Human shell: `mosh contabo-ts`.
- The `mosh` shell alias is `mosh --ssh=/usr/bin/ssh` because Nix OpenSSH does not implement Apple's `UseKeychain`, and mosh otherwise refuses to parse `~/.ssh/config`.

## Firewall

UFW is active:

- default deny incoming
- default allow outgoing
- default deny routed
- allow in on `tailscale0`
- allow `41641/udp` (Tailscale direct path)

Public SSH and public mosh are closed. `ssh contabo` and `mosh contabo` time out by design.

OpenSSH listens on `0.0.0.0:22`, but UFW only admits it on `tailscale0`. Mosh uses UDP 60000–61000; `mosh-server` binds to the address the SSH handshake reached, and over the tailnet it is admitted by `tailscale0`.

```
sudo ufw status verbose
```

Disable only from the console: `sudo ufw disable`. Re-enable with `sudo ufw enable`.

## sshd

Effective settings:

```
passwordauthentication no
permitrootlogin no
pubkeyauthentication yes
```

Files:

- `/etc/ssh/sshd_config.d/50-cloud-init.conf` — `PasswordAuthentication` edited to `no` (first value wins in OpenSSH).
- `/etc/ssh/sshd_config.d/99-dev-hardening.conf` — `PasswordAuthentication no`, `PermitRootLogin no`, `PubkeyAuthentication yes`.

Check:

```
sudo sshd -T | grep -E '^(passwordauthentication|permitrootlogin|pubkeyauthentication)'
```

## Users and sudo

| User | Purpose | Login | Notes |
|---|---|---|---|
| `root` | break-glass only | Contabo VNC console | password in the password manager; `PermitRootLogin no` |
| `dev` | daily user and all agents | SSH key over the tailnet | uid 1001; groups `sudo`, `docker`, `users`; home `/home/dev`; shell `/home/dev/.nix-profile/bin/zsh` (added to `/etc/shells`) |
| `nixbld1-32` | Nix build users | none | created by the Nix installer |
| `tailscale`, `docker` | service users | none | created by the packages |

- `dev` password is in the password manager. Needed for interactive `sudo` if the NOPASSWD file is removed.
- `dev` SSH key: `~/.ssh/contabo_agent` on the Mac; public key in `/home/dev/.ssh/authorized_keys`.
- Temporary passwordless sudo: `/etc/sudoers.d/90-dev-provisioning` (`dev ALL=(ALL) NOPASSWD:ALL`). Remove it when unattended setup is done, or keep deliberately.
- Root SSH is disabled. Root is console-only.
- No other human accounts. Do not create one per agent; use `dev` and git worktrees.

## Installed stack

As built:

- Nix (Determinate 3.24.2) 2.35.3
- Home Manager 26.11-pre
- zsh, tmux, mosh, nvim, git, gh, gcloud, node 24, uv, mise
- `tree-sitter` 0.26.8, `gcc` 15.2.0, `unzip`, Python 3.13 with pip — for nvim parsers and Mason
- Claude Code 2.1.319
- Codex CLI 0.167.0
- OpenCode 2.2.6 (`@opencode/cli`, v2)
- Docker 29.9.3; `dev` in the `docker` group
- Tailscale 1.104.5
- devconfig extras: ripgrep, fd, fzf, direnv, lazygit, yazi, btop
- nvim: 22 tree-sitter parsers in `~/.local/share/nvim/site/parser`; Mason tools in `~/.local/share/nvim/mason/packages`

Versions drift. Check with `claude --version`, `codex --version`, `opencode --version`, `docker --version`, `tailscale version`.

## devconfig

- Repo: `~/projects/devconfig`, public clone.
- Server output: `linux-x86-server`.
- `DEVCONFIG_MODE=server` is exported from `~/.zshenv`, so `devconfig switch` stays headless and does not install Ghostty or xclip.
- After a pull: `cd ~/projects/devconfig && git pull --ff-only && devconfig switch`.
- `devconfig agents-setup` installs/upgrades OpenCode v2 (`@opencode/cli`) and Codex. `devconfig switch` does **not** install them.
- Non-interactive PATH includes `/nix/var/nix/profiles/default/bin`, `~/.nix-profile/bin`, `~/.local/bin`, `~/bin` via `programs.zsh.envExtra`. This matters for agents and Orca.
- Agent config is symlinked into the repo: `~/.claude`, `~/.codex`, `~/.config/opencode`.
- Orca hooks and the `orca-cli` skill are in the repo and symlinked.
- `~/.secrets` is a template, mode 600. Fill it; never commit it.
- `~/.gitconfig-guifry` is the personal GitHub noreply identity. `~/.gitconfig-kpler` is a placeholder; fix it before committing work repos.

## Provisioning

`bootstrap.sh --mode server` runs `scripts/server-provision.sh` after home-manager. It is idempotent; re-run with `devconfig server-provision`.

It applies:

- 4 GB swap if none exists
- timezone `Europe/London`
- `/etc/gai.conf` IPv4 preference
- netplan DNS fallbacks `1.1.1.1` / `9.9.9.9` (only if missing)
- `netplan apply` and the IPv6 default route; installs `devconfig-ipv6-route.service` to re-apply at boot
- sshd key-only, root login off — only when `dev` already has `authorized_keys`
- Docker and the `docker` group
- the Tailscale package (no auth)
- UFW only when Tailscale is `Running`; otherwise it prints the follow-up command

Flags:

```
--firewall      force UFW on
--no-firewall   never touch UFW
--no-docker     skip Docker
```

Requires passwordless sudo, normally `/etc/sudoers.d/90-dev-provisioning`. After Tailscale is authenticated, run `devconfig server-provision` again so UFW is enabled with the tailnet rules.

## Orca

Mode since 2026-11-17: **headless Orca server on the host**, systemd user service, laptop and phone pair to it directly over the tailnet. No SSH tunnel, no laptop-managed runtime.

- Use `contabo-ts` as the SSH host. OpenSSH over the tailnet, key auth, port forwarding available.
- Do **not** use `contabo` (public, firewalled).
- Tailscale SSH is off on purpose.
- Orca skill: `~/.agents/skills/orca-cli`.

Install (server-only build, no Electron, no FUSE, no display):

```
mkdir -p ~/.local/lib ~/.local/bin
curl -sL https://github.com/stablyai/orca/releases/download/v<ver>/orca-server-linux-x64.tar.gz | tar xz -C ~/.local/lib
ln -sf ~/.local/lib/orca-server-<ver>-linux-x64/bin/orca-ide ~/.local/bin/orca-ide
```

Service:

```
orca-ide serve service install --port 6768
loginctl enable-linger dev
```

Then fix the two things `service install` gets wrong by default, in `~/.config/systemd/user/orca-serve.service.d/override.conf`:

```
[Service]
Environment=ORCA_USER_DATA_PATH=/home/dev/.orca
ExecStart=
ExecStart=/home/dev/.local/bin/orca-ide serve --supervise --no-pairing --port 6768 --pairing-address 100.109.251.16
```

- **Data root trap:** the CLI defaults to `~/.config/orca` (empty profile). All worktrees, terminals and device tokens live in `~/.orca`. Without the override the service starts a blank profile, shows zero workspaces and fails the client handshake with `unexpected E2EE handshake frame`. Prefix any CLI call with `ORCA_USER_DATA_PATH=/home/dev/.orca` for the same reason.
- The advertised endpoint must be the tailnet address, otherwise clients dial `127.0.0.1`.

### Pairing

```
ORCA_USER_DATA_PATH=/home/dev/.orca orca-ide pair --mobile --address 100.109.251.16   # phone QR + link
ORCA_USER_DATA_PATH=/home/dev/.orca orca-ide pair --address 100.109.251.16            # laptop access link
orca environment add --name contabo-ts --pairing-code '<link>'                        # on the Mac
```

- Only the host's own user can mint offers. Run from a paired client and it fails with `Method 'pairing.createOffer' needs the 'pairing-admin' permission, which this paired client was not granted`.
- Offers can be minted while the service runs; `--no-pairing` only suppresses the offer printed at startup.
- Tailscale on the phone is required. `--mobile --relay` needs a signed-in desktop app and a headless orcad has none, so Relay is not an option here.
- A link carries a device token. Treat it as a password. Paired devices and roots of trust live in `~/.orca/orca-devices.json`; revoke by removing the entry or from Shared Server Access on a desktop-hosted server.

### What each client sees

- Phone: one host row per machine name (`contabo-factory`, `guils-macbook-pro`). New Workspace asks which host when more than one is connected. The laptop row goes unavailable when the laptop sleeps, by design; the server row never depends on the laptop.
- Laptop: `contabo-ts` as a paired environment over `ws://100.109.251.16:6768`, alongside its own local runtime. Local worktrees are unaffected.
- Settings → Remote Orca Servers → Advanced → Active Server decides whether new projects default to the server. Leave it unset and everything new stays local.
- Worktrees are owned by the host, so both clients see the same set. A sidebar filter hides other clients' workspaces if wanted.

### Decommissioning the old managed runtime

The previous model was a laptop-deployed orcad over SSH. Replaced 2026-11-17.

- `orca environment rm` is refused for an SSH-managed server: `its pairing cannot be replaced or removed here`. Use `stop --yes` to decommission, or `forget --yes` when the host is gone.
- `stop` refuses while terminals are live (`6 terminals are still running on this host`). Close them first, per worktree, from the Mac:

```
orca worktree ps --environment contabo-ts --json        # collect ids
orca terminal close --worktree <id> --all --environment contabo-ts
```

  This durably drops terminal tabs, layouts and agent-resume records. Worktrees, branches and files stay.

### Gotchas found the hard way

- **Pinned bind blocks pairing.** A runtime started with `--bind 127.0.0.1` refuses to widen: `Runtime bind address is pinned to 127.0.0.1; refusing to widen to all interfaces`. Every pairing variant fails, relay included. Only a runtime started without that pin can be paired.
- **Killing tmux does not stop orcad.** The serve launched in tmux detaches; its orcad keeps `0.0.0.0:6768` and the new service then fails with `PinnedPortUnavailableError` / `EADDRINUSE`. `pgrep -af orcad.js` can miss it because the entry point is `orcad/out/cli/index.js`. Find the listener, read `/proc/<pid>/cgroup` — a `tmux-spawn-...scope` means an orphan — kill it, then `systemctl --user restart orca-serve.service`.
- **The deployment bundle cannot serve.** `~/.orca/cli/bin/orca serve` refuses: `This 'orca' command isn't running from an installed Orca app`. That bundle CLI can still talk to a running runtime (`pair`, `terminal`, `worktree`) but not start one. The home-manager wrapper `~/bin/orca` does not know about the bundle and prints `orca CLI not found`; call the bundle path directly.
- **One Orca per profile per host.** A second `serve` exits 3; `--reclaim-stale-lock --yes` clears a stale lock.

### Versions

- Server 1.4.259 against desktop 1.4.255 works: workspaces list and no protocol complaint. Keep clients within a patch or two, since a mismatch blocks the host until updated.
- The `orca-server-linux-x64.tar.gz` asset only exists from 1.4.259. At 1.4.255 only AppImages are published (255MB), so matching an old desktop means extracting an AppImage instead.

### Verify

```
curl -m 5 -s -o /dev/null -w '%{http_code}\n' http://100.109.251.16:6768/   # 404 = reachable
orca worktree ps --environment contabo-ts --json                            # workspace count, from the Mac
```

Journal lines that mean healthy (`journalctl --user -u orca-serve.service`): `Orca server ready`, `Bound endpoint: ws://0.0.0.0:6768`, `Advertised endpoint: ws://100.109.251.16:6768`, `Terminal daemon: live`.

Note on the startup log: `Accepting connections from any address: N paired device(s) predate the public-address check` is expected while old tokens exist. Add `--refuse-public` for a hard block.

State as of 2026-11-17:

- `ssh contabo-ts` works: OpenSSH, key auth, port forwarding, UFW tailnet only.
- Claude and Codex are logged in; OpenCode 2.2.6 has the DeepSeek credential.
- Orca 1.4.224+ supports OpenCode 2.x in Native Chat; the old status-plugin failure was fixed after 1.4.200. Use a current Orca.
- `gh` is **not** logged in. Orca's own GitHub OAuth may work for its UI, but agents need `gh auth login` for CLI PR work.

## Provider auth

Not done at build time:

```
gh auth login
claude auth login
codex login --device-auth
opencode auth login
gcloud auth login --no-launch-browser
```

Checks:

```
gh auth status
claude auth status
codex login status
opencode auth list
```

## Break-glass: lost access

The console is independent of SSH, Tailscale and the key.

1. Contabo control panel → VPS → **VNC console**.
2. Log in as root with the password in the password manager.
3. Fix whatever is broken:
   - `sudo ufw disable`
   - `sudo tailscale logout && sudo tailscale up --ssh=false --hostname contabo-factory`
   - add a new public key to `/home/dev/.ssh/authorized_keys`
4. Re-enable UFW when done.

If the Tailscale account is lost, the VM is not lost. Create or join a new tailnet and re-auth from the console. If the Mac is lost, any device on the tailnet can SSH with the key; otherwise use the console.

The only way to truly lose the VM is: public SSH closed, Tailscale account gone, and no Contabo access. Keep the Contabo credentials and 2FA safe, and back up `~/.ssh/contabo_agent`.

## Troubleshooting

### `ssh contabo-ts` times out

1. Is Tailscale connected on the Mac? `tailscale status`, menu bar.
2. `tailscale ping contabo-factory` — direct or relay.
3. Is the VM running? Contabo panel.
4. Is UFW blocking the tailnet? Console; `sudo ufw status verbose`.
5. `sudo systemctl status tailscaled` on the VM.

### `ssh contabo` times out

Expected. Public SSH is closed. Use `contabo-ts` or the console.

### mosh: `Bad configuration option: usekeychain`

Nix OpenSSH does not support Apple's `UseKeychain`. The `mosh` alias uses `/usr/bin/ssh`. Open a new shell, or run:

```
mosh --ssh=/usr/bin/ssh contabo-ts
```

Check the server side: `ss -ulnp | grep mosh`.

### `Permission denied (publickey)`

`ssh -v contabo-ts`; check `~/.ssh/contabo_agent`, `~/.ssh/authorized_keys`, and permissions (`700` on `.ssh`, `600` on files). The console can add the key.

### Tailscale not connecting

```
sudo tailscale status
sudo systemctl status tailscaled
sudo tailscale up --ssh=false --hostname contabo-factory
```

Approve the printed URL. UFW must allow `41641/udp` and `tailscale0`.

### Anthropic API times out

This is the general IPv6 trap, not an Anthropic-specific problem. The VM has a global IPv6 address; if its IPv6 default route is missing, any AAAA domain can hang for 10 seconds in clients that try IPv6 first and do not fall back. The native Claude binary is one of those clients.

The route is now static in `/etc/netplan/50-cloud-init.yaml`:

```
default via fe80::1 dev eth0 proto static metric 1024 onlink
```

Check it:

```
ip -6 route show default
ping -6 -c 1 2607:6bc0::10
curl -6 -o /dev/null -w '%{http_code}\n' --max-time 10 https://api.anthropic.com/
```

`404` means the API is reachable over IPv6. If the route is missing:

```
sudo netplan apply
ip -6 route show default
```

If it still does not appear, fix the netplan file or use the Contabo console.

Fallback if IPv6 cannot be fixed: pin the API to IPv4 in `/etc/hosts`.

```
160.79.104.10 api.anthropic.com
```

That is per-domain whack-a-mole; remove it once IPv6 works. `/etc/gai.conf` carries `precedence ::ffff:0:0/96  100` for glibc tools, but the native Claude binary ignores it. Node tools can use `NODE_OPTIONS=--dns-result-order=ipv4first`.

If IPv4 also times out, check the Contabo location against Anthropic's supported countries and test the same request from another host.

### Locked out after a UFW change

Console → `sudo ufw disable`. Inspect `sudo ufw status verbose`; re-enable with the tailnet and 41641 rules.

### Orca cannot connect

- Use `contabo-ts`, not `contabo`.
- Phone and laptop dial `ws://100.109.251.16:6768`. Tailscale on the client must be connected; UFW must allow `tailscale0`.
- `systemctl --user status orca-serve.service` (export `XDG_RUNTIME_DIR=/run/user/$(id -u)` over non-login ssh).
- `ss -tln | grep 6768` — if something outside the service holds the port, an orphan orcad survived a tmux/serve run. Kill it and `systemctl --user restart orca-serve.service`.
- `unexpected E2EE handshake frame` or an empty workspace list means the service is on the wrong data root. Check `ORCA_USER_DATA_PATH` in the drop-in override.
- Laptop pairing is per host: `orca environment list` and re-add with a fresh access link if the token was revoked.

### devconfig switch fails

```
cd ~/projects/devconfig
git pull --ff-only
DEVCONFIG_MODE=server devconfig switch
```

If `nix` is missing, start a login shell. `devconfig doctor` for the rest. Nvim LSPs are skipped in server mode; run `devconfig nvim-setup` if wanted.

### nvim parser or Mason errors

`tree-sitter: command not found`, `unzip` missing, or `python3`/pip failures on first start mean the nvim toolchain is incomplete. devconfig now includes `tree-sitter`, `gcc`, `unzip`, and Python 3.13 with pip.

```
devconfig switch
nvim --headless "+Lazy! sync" +qa
nvim --headless "+MasonToolsInstallSync" +qa
```

The first run compiles 22 parsers. After that, startup is about 0.2 s. `image.nvim: cannot query terminal size` is harmless in headless mode.

### Disk full

```
df -h /
docker system df
du -sh ~/projects/*
nix-collect-garbage -d
```

Remove old worktrees. Contabo can resize the disk; grow the partition with `growpart` and `resize2fs`.

### Cloud-init failed units

```
sudo systemctl reset-failed cloud-init.service cloud-final.service
```

Harmless on Contabo; network and SSH work.

### DNS or downloads fail

```
resolvectl status
resolvectl query github.com
curl -I https://github.com
```

Netplan has Contabo's resolvers plus `1.1.1.1` and `9.9.9.9` as fallbacks. If queries fail, validate and reapply:

```
sudo netplan generate
sudo netplan apply
```

Check `/etc/netplan/50-cloud-init.yaml` if it persists. Transient DNS failures happened during the first mise install and a git pull.

### After a reboot

```
ssh contabo-ts
systemctl --failed
docker ps
tailscale status
export XDG_RUNTIME_DIR=/run/user/$(id -u)
systemctl --user status orca-serve.service
ss -tln | grep 6768
```

The Orca server needs `loginctl enable-linger dev` plus an enabled unit, or it only starts after a login. `ssh.service` is disabled by design (Tailscale SSH is not used either, but tailscaled carries the tailnet, so `ssh contabo-ts` works at boot through OpenSSH on `tailscale0`).

## Rebuild from scratch

1. Contabo Cloud VPS 8, Ubuntu 24.04, add `~/.ssh/contabo_agent.pub` for `dev` (or root first). Give `dev` passwordless sudo.
2. Install Nix: `curl --proto '=https' --tlsv1.2 -sSf -L https://install.determinate.systems/nix | sh -s -- install --no-confirm`.
3. `curl -fsSL https://raw.githubusercontent.com/guifry/devconfig/master/bootstrap.sh | bash -s -- --mode server --yes`. This runs `server-provision.sh` (swap, DNS, IPv6, sshd, Docker, Tailscale package). UFW is skipped because Tailscale is not authenticated yet.
4. `sudo tailscale up --ssh=false --hostname contabo-factory`, approve the URL.
5. `devconfig server-provision` again — now Tailscale is `Running`, so UFW is enabled with the tailnet rules.
6. Auth: `gh auth login`, `claude auth login`, `codex login --device-auth`, `opencode auth login`, `gcloud auth login --no-launch-browser`.
7. Orca: install the server-only build, enable the service and linger, set the data-root and tailnet-address override, then pair the phone and the Mac (see the Orca section). Do **not** add `contabo-ts` as an SSH host in Orca and let the desktop deploy its managed runtime — that pins the bind to `127.0.0.1` and blocks mobile pairing.

## Secrets

Never commit: private keys, passwords, Tailscale auth keys, provider tokens, `~/.secrets`, `.env`. This repository is public.
