---
name: contabo-factory
description: Operate and troubleshoot the Contabo factory VM (contabo-factory) — SSH and mosh over Tailscale, UFW lockout, sshd, Docker, Nix/devconfig, and Orca. Use when the user mentions Contabo, contabo-ts, the factory VM, Tailscale on that server, cannot SSH, locked out, UFW, or asks about that host.
---

# Contabo factory

Read `REFERENCE.md` in this skill before changing anything on the host.

- Human shell: `mosh contabo-ts`
- SSH: `ssh contabo-ts` — OpenSSH over Tailscale, key auth
- Public `contabo` is firewalled off. Do not re-enable it without the console.
- Break-glass: Contabo control panel → VPS → VNC console → root.
- Orca runs as a systemd user service on the host (`orca-serve.service`, orcad on `0.0.0.0:6768`, advertised as `100.109.251.16`). Phone and Mac pair to it directly over the tailnet. Always pass `ORCA_USER_DATA_PATH=/home/dev/.orca` to CLI calls; the default profile is empty.

```
export XDG_RUNTIME_DIR=/run/user/$(id -u)
systemctl --user status orca-serve.service
systemctl --user restart orca-serve.service
journalctl --user -u orca-serve.service -n 50
ss -tln | grep 6768
```

Never put passwords, private keys, or tokens in this repo.
