#!/bin/bash

REPO="${DEVCONFIG_PATH:-$HOME/projects/devconfig}"

if [ ! -d "$REPO" ]; then
  echo "Error: devconfig repo not found at $REPO"
  echo "Set DEVCONFIG_PATH or clone to ~/projects/devconfig"
  exit 1
fi

cd "$REPO"

export NIX_CONFIG="experimental-features = nix-command flakes"

UNAME=$(uname)
ARCH=$(uname -m)
IS_DARWIN=false

if [[ "$UNAME" == "Darwin" ]]; then
  IS_DARWIN=true
  [[ "$ARCH" == "arm64" ]] && CONFIG="darwin-arm64" || CONFIG="darwin-x86"
else
  [[ "$ARCH" == "aarch64" ]] && CONFIG="linux-arm64" || CONFIG="linux-x86"
fi

SERVER_MODE=false
for arg in "$@"; do
  [[ "$arg" == "--server" ]] && SERVER_MODE=true
done
[[ "${DEVCONFIG_MODE:-}" == "server" ]] && SERVER_MODE=true
if [[ "$SERVER_MODE" == true ]]; then
  if [[ "$IS_DARWIN" == true ]]; then
    echo "ERROR: server mode is Linux-only." >&2
    exit 1
  fi
  CONFIG="${CONFIG}-server"
fi

# Homebrew's installer does not add itself to PATH on Apple Silicon, and a shell
# started before home-manager ran will not have it either. Look in the known
# locations before concluding it is absent — otherwise brew bundle is skipped
# silently and no GUI apps get installed.
ensure_brew_on_path() {
  command -v brew &>/dev/null && return 0
  for candidate in /opt/homebrew/bin/brew /usr/local/bin/brew; do
    if [[ -x "$candidate" ]]; then
      eval "$("$candidate" shellenv)"
      return 0
    fi
  done
  return 1
}

# Names match `ensure_installed` in nvim/init.lua — keep the two in sync.
NVIM_TOOLS="basedpyright ruff typescript-language-server lua-language-server stylua tree-sitter-cli debugpy"

# Pure stat check: no nvim launch, no network. Safe to call from switch.
nvim_tools_present() {
  local pkgs="$HOME/.local/share/nvim/mason/packages"
  for tool in $NVIM_TOOLS; do
    [ -e "$pkgs/$tool" ] || return 1
  done
  return 0
}

# Heavy, one-time. Called by bootstrap.sh and by `devconfig mise-setup` — never
# by `switch`. The official installer puts mise in ~/.local/bin (already on
# PATH), which is writable — the nix-store copy couldn't self-update, which is
# why this is not a nix package. `mise self-update` runs on `devconfig update`.
cmd_mise_setup() {
  if command -v mise &>/dev/null && [[ "$(dirname "$(command -v mise)")" == "$HOME/.local/bin" ]]; then
    echo "mise already installed at ~/.local/bin."
    return 0
  fi
  echo "Installing mise to ~/.local/bin..."
  curl https://mise.run | sh || {
    echo "  WARNING: mise install failed — run 'devconfig mise-setup' later" >&2
    return 1
  }
  echo "mise ready: $(~/.local/bin/mise --version)"
}

# Heavy, one-time. Called by bootstrap.sh and by `devconfig hermes-setup` — never
# by `switch`. Official installer clones into ~/.hermes/hermes-agent and publishes
# the launcher to ~/.local/bin (writable, so `hermes update` works).
cmd_hermes_setup() {
  if [[ -x "$HOME/.local/bin/hermes" ]]; then
    echo "Hermes already installed at ~/.local/bin."
    return 0
  fi
  echo "Installing Hermes Agent..."
  # Installer appends a PATH line to ~/.zprofile unless it already matches; if
  # the managed .zprofile predates that line the write fails, so use bash then.
  local hermes_shell="${SHELL:-/bin/zsh}"
  if [[ "$hermes_shell" == */zsh ]] && ! grep -Eq '^[[:space:]]*([^#[:space:]].*)?PATH=.*\.local/bin' "$HOME/.zprofile" 2>/dev/null; then
    hermes_shell=/bin/bash
  fi
  curl -fsSL https://hermesagent.com/install.sh | SHELL="$hermes_shell" bash || {
    echo "  WARNING: Hermes install failed — run 'devconfig hermes-setup' later" >&2
    return 1
  }
  echo "hermes ready: $("$HOME/.local/bin/hermes" --version 2>/dev/null || echo installed)"
}

# Heavy, one-time. Called by bootstrap.sh and by `devconfig nvim-setup` — never
# by `switch`.
cmd_nvim_setup() {
  # codecompanion's Claude adapter needs the ACP bridge on PATH. Installed to
  # ~/.local (already on PATH) rather than npm's global prefix, which lives in the
  # read-only nix store.
  if command -v npm &>/dev/null; then
    if ! command -v claude-code-acp &>/dev/null; then
      echo "Installing claude-code-acp (codecompanion Claude adapter)..."
      npm install -g --prefix "$HOME/.local" @zed-industries/claude-code-acp \
        || echo "  WARNING: install failed — codecompanion falls back to npx"
    else
      echo "claude-code-acp already installed."
    fi
  else
    echo "WARNING: npm not found — skipping claude-code-acp"
  fi

  echo "Syncing nvim plugins..."
  nvim --headless "+Lazy! sync" +qa 2>/dev/null || true

  if nvim_tools_present; then
    echo "LSPs, formatters and debug adapters already installed."
  else
    echo "Installing LSPs, formatters and debug adapters (mason)..."
    nvim --headless "+MasonToolsInstallSync" +qa 2>/dev/null \
      || nvim --headless "+MasonToolsInstall" "+sleep 90" +qa 2>/dev/null \
      || echo "  (incomplete — mason will finish on first nvim launch)"
  fi

  echo "nvim ready."
}

# Same problem as brew: a shell that did not source the nix profile (non-login shell,
# script, cron, a terminal opened before install) has no `nix` on PATH.
ensure_nix_on_path() {
  command -v nix &>/dev/null && return 0
  local profile=/nix/var/nix/profiles/default/etc/profile.d/nix-daemon.sh
  [ -f "$profile" ] && . "$profile"
  command -v nix &>/dev/null
}

run_home_manager() {
  if command -v home-manager &>/dev/null; then
    home-manager "$@"
  else
    nix run home-manager -- "$@"
  fi
}

cmd_switch() {
  if ! ensure_nix_on_path; then
    echo "ERROR: nix not found. Install it, or open a new shell." >&2
    return 1
  fi

  echo "Applying nix config..."
  run_home_manager switch --impure --flake ".#$CONFIG" || return 1

  if [[ "$IS_DARWIN" == "true" && -f "$REPO/Brewfile" ]]; then
    if ensure_brew_on_path; then
      echo "Applying brew packages..."

      # Homebrew 6 refuses to load casks from third-party taps until they are
      # explicitly trusted. Every tap declared in the Brewfile is already an explicit
      # choice to install from it, so trust exactly those — no more.
      # Trust is recorded in ~/.homebrew/trust.json (or $XDG_CONFIG_HOME/homebrew/).
      brewfile_taps=$(grep -E '^[[:space:]]*tap[[:space:]]+"' "$REPO/Brewfile" 2>/dev/null \
        | sed -E 's/.*"([^"]+)".*/\1/')
      for t in $brewfile_taps; do
        brew tap "$t" 2>/dev/null || true
        if brew trust --help &>/dev/null; then
          echo "  Trusting tap: $t"
          brew trust --tap "$t" 2>/dev/null \
            || echo "    WARNING: could not trust $t — casks from it will be refused"
        fi
      done

      brew update
      if ! brew bundle --file="$REPO/Brewfile" --verbose; then
        echo ""
        echo "########################################################"
        echo "# brew bundle FAILED — GUI apps are NOT installed.     #"
        echo "# Fix the error above, then re-run: devconfig switch   #"
        echo "########################################################"
        return 1
      fi
    else
      echo ""
      echo "########################################################"
      echo "# Homebrew not found — GUI apps were NOT installed.    #"
      echo "# (AeroSpace, Ghostty, Raycast, Bloom, Maccy, Kap...)   #"
      echo "# Install Homebrew, then re-run: devconfig switch      #"
      echo "########################################################"
      echo ""
    fi
  fi

  if [[ "$IS_DARWIN" == "true" ]] && [ -d "/Applications/AeroSpace.app" ]; then
    echo "Registering AeroSpace as login item..."
    osascript -e 'tell application "System Events" to make login item at end with properties {path:"/Applications/AeroSpace.app", hidden:false}' 2>/dev/null || true
  fi

  echo "Syncing nvim plugins..."
  nvim --headless "+Lazy! sync" +qa 2>/dev/null || true

  # Deliberately NOT installing mason tools here — switch must stay fast. Just a
  # stat check (no nvim launch, no network) so a gap never goes unnoticed.
  if ! nvim_tools_present; then
    echo ""
    echo "NOTE: some nvim LSPs/formatters are missing. Run: devconfig nvim-setup"
  fi

  echo ""
  echo "Done. Run 'reload' or open new terminal to apply shell changes."

  if [[ "$IS_DARWIN" == "true" ]]; then
    echo ""
    echo "NOTE: key repeat settings (fast backspace) are written to NSGlobalDomain,"
    echo "      but macOS caches them per process. Already-running apps keep the old"
    echo "      behaviour until relaunched, and the login session until you log out."
    echo "      Log out and back in to apply everywhere."
  fi

  if [[ "$IS_DARWIN" == "true" && -f "$REPO/macos-manual-apps.md" ]]; then
    echo ""
    echo "─────────────────────────────────────"
    echo "MANUAL APPS (install these yourself):"
    echo "─────────────────────────────────────"
    awk '/^# macOS Manual Apps/,/^# macOS Manual Config/{if(/^## /)print "  • " substr($0,4)}' "$REPO/macos-manual-apps.md"
    echo ""
    echo "─────────────────────────────────────"
    echo "MANUAL CONFIG (installed, import config via app UI):"
    echo "─────────────────────────────────────"
    awk '/^# macOS Manual Config/,0{if(/^## /)print "  • " substr($0,4)}' "$REPO/macos-manual-apps.md"
    echo ""
    echo "See $REPO/macos-manual-apps.md for details."
  fi
}

cmd_update() {
  echo "Updating flake inputs..."
  nix flake update

  if [[ "$IS_DARWIN" == "true" ]]; then
    echo "Updating brew..."
    brew update
  fi

  if command -v mise &>/dev/null; then
    echo "Updating mise..."
    mise self-update --yes 2>/dev/null || echo "  (mise self-update failed — check later)"
  fi

  if command -v hermes &>/dev/null; then
    echo "Updating Hermes..."
    hermes update 2>/dev/null || echo "  (hermes update failed — check later)"
  fi

  cmd_switch
}

cmd_doctor() {
  ./scripts/doctor.sh
}

cmd_sync() {
  ./scripts/agent-sync "$@"
}

cmd_clean() {
  echo "Cleaning old nix generations..."
  nix-collect-garbage -d

  if [[ "$IS_DARWIN" == "true" ]]; then
    echo "Cleaning brew cache..."
    brew cleanup
  fi
}

cmd_edit() {
  ${EDITOR:-nvim} "$REPO/home.nix"
}

cmd_status() {
  echo "Nix Store"
  echo "========="
  echo "Size: $(du -sh /nix/store 2>/dev/null | cut -f1)"
  echo ""
  echo "Generations:"
  ls -la ~/.local/state/nix/profiles/home-manager-* 2>/dev/null | wc -l | xargs echo "Count:"
  ls -lt ~/.local/state/nix/profiles/home-manager-* 2>/dev/null | head -5

  if [[ "$IS_DARWIN" == "true" ]]; then
    echo ""
    echo "Brew"
    echo "===="
    echo "Packages: $(brew list | wc -l | xargs)"
    echo "Casks: $(brew list --cask | wc -l | xargs)"
  fi
}

cmd_agents_setup() {
  local npm_bin
  npm_bin="$(command -v npm 2>/dev/null || true)"
  if [[ -z "$npm_bin" && -x "$HOME/.nix-profile/bin/npm" ]]; then
    npm_bin="$HOME/.nix-profile/bin/npm"
  fi
  if [[ -z "$npm_bin" ]]; then
    echo "ERROR: npm not found. Run 'devconfig switch' first." >&2
    return 1
  fi

  echo "Installing OpenCode v2 and Codex..."
  "$npm_bin" uninstall -g --prefix "$HOME/.local" opencode-ai >/dev/null 2>&1 || true
  "$npm_bin" install -g --prefix "$HOME/.local" @opencode/cli @openai/codex || return 1
  echo "opencode: $("$HOME/.local/bin/opencode" --version 2>/dev/null || echo '?')"
  echo "codex:    $("$HOME/.local/bin/codex" --version 2>/dev/null || echo '?')"
}

cmd_server_provision() {
  "$REPO/scripts/server-provision.sh" "$@"
}

cmd_help() {
  echo "devconfig - manage your dev environment"
  echo ""
  echo "Usage: devconfig [command]"
  echo ""
  echo "Commands:"
  echo "  switch    Apply config changes (--server for a headless box)"
  echo "  update    Update flake inputs + brew + apply"
  echo "  doctor    Check installed components"
  echo "  sync      Check agent skills/commands are in devconfig (--fix to pull them in)"
  echo "  nvim-setup  Install nvim LSPs/formatters + claude-code-acp (slow, one-time)"
  echo "  mise-setup  Install mise to ~/.local/bin (slow, one-time)"
  echo "  hermes-setup  Install Hermes Agent to ~/.local/bin (slow, one-time)"
  echo "  agents-setup  Install/upgrade OpenCode v2 and Codex"
  echo "  server-provision  Apply system fixups (swap, DNS, IPv6, sshd, Docker, Tailscale, UFW)"
  echo "  status    Show nix store size + generations"
  echo "  clean     Garbage collect old generations"
  echo "  edit      Open home.nix in editor"
  echo ""
  echo "Config files:"
  echo "  home.nix  - Nix packages + dotfiles (cross-platform)"
  echo "  Brewfile  - macOS brew packages"
  echo ""
  echo "Run without arguments for interactive menu."
}

show_menu() {
  echo "devconfig"
  echo "========="
  echo ""
  echo "1) switch  - Apply config changes"
  echo "2) update  - Update flake inputs + brew + apply"
  echo "3) doctor  - Check installed components"
  echo "4) sync    - Check agent skills/commands are in devconfig"
  echo "5) status  - Show nix store size + generations"
  echo "6) clean   - Garbage collect old generations"
  echo "7) edit    - Open home.nix in editor"
  echo "8) nvim-setup - Install nvim LSPs/formatters (slow, one-time)"
  echo "9) mise-setup - Install mise to ~/.local/bin (slow, one-time)"
  echo "10) hermes-setup - Install Hermes Agent to ~/.local/bin (slow, one-time)"
  echo "q) quit"
  echo ""
  read -p "Select: " choice < /dev/tty

  case $choice in
    1|switch)  cmd_switch ;;
    2|update)  cmd_update ;;
    3|doctor)  cmd_doctor ;;
    4|sync)    cmd_sync ;;
    5|status)  cmd_status ;;
    6|clean)   cmd_clean ;;
    7|edit)    cmd_edit ;;
    8|nvim-setup) cmd_nvim_setup ;;
    9|mise-setup) cmd_mise_setup ;;
    10|hermes-setup) cmd_hermes_setup ;;
    q|quit)    exit 0 ;;
    *)         echo "Invalid option" ;;
  esac
}

case "${1:-}" in
  switch)  cmd_switch ;;
  update)  cmd_update ;;
  doctor)  cmd_doctor ;;
  sync)    shift; cmd_sync "$@" ;;
  nvim-setup) cmd_nvim_setup ;;
  mise-setup) cmd_mise_setup ;;
  hermes-setup) cmd_hermes_setup ;;
  agents-setup) cmd_agents_setup ;;
  server-provision) shift; cmd_server_provision "$@" ;;
  status)  cmd_status ;;
  clean)   cmd_clean ;;
  edit)    cmd_edit ;;
  help|-h|--help)  cmd_help ;;
  "")      show_menu ;;
  *)       echo "Unknown command: $1"; cmd_help; exit 1 ;;
esac
