# Antigravity config

Antigravity (Google's agent IDE plus the `agy` CLI) reads the same skills as the
other agents:

| Path | Symlinked to |
|------|--------------|
| `~/.gemini/config/skills` | `agents/shared/skills` |

`~/.gemini/config/skills` is the global skills directory shared by the IDE and the
CLI. The legacy IDE path `~/.gemini/antigravity/skills` is also still read, and the
CLI additionally scans `~/.gemini/skills`, `~/.gemini/antigravity-cli/skills` and,
since 1.5.16, `~/.agents/skills` — which already points at the same directory, so
nothing else needs wiring.

Skills are `SKILL.md` directories with `name` and `description` frontmatter, the
same open format Claude Code, Codex and opencode use. Discovery is one level deep:
`skills/<skill-name>/SKILL.md`, with symlinked skill folders followed.

**Verified** against `agy` 1.5.20 (Linux):

- `~/.gemini/config/skills` is the documented global path for both the app and the
  CLI. `~/.agents/skills` global discovery was fixed in agy 1.5.16 (issue #103).
- Because the directory is symlinked into devconfig, a skill created from the app's
  Skills pane lands in `agents/shared/skills` and shows up as uncommitted work.

## Not wired

Instructions (`AGENTS.md`) and commands are not wired for Antigravity yet. It reads
`AGENTS.md` from the workspace and has its own workflows/skills model, so pointing
`~/.gemini/config/` at `agents/shared/` wholesale would be wrong. Only skills are
shared so far.
