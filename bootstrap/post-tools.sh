#!/bin/sh
# Setup that needs tools from [tools]. Runs as the `bootstrap` task (last step of
# mise bootstrap) on every run; keep it idempotent.
set -eu

# corepack shims in node's bin shadow the pnpm / yarn that mise manages, and
# mise's npm backend then picks the wrong pnpm (ERR_PNPM_NO_GLOBAL_BIN_DIR).
# Use each install's own corepack: node >= 25 no longer bundles corepack, so
# `mise exec node -- corepack` fails when the default node is newer.
for shim in "$HOME"/.local/share/mise/installs/node/*/bin/pnpm; do
  bin=${shim%/pnpm}
  if [ -e "$shim" ] && [ -e "$bin/corepack" ]; then
    "$bin/node" "$bin/corepack" disable --install-directory "$bin"
  fi
done

# zsh plugins: fetch them here (plugins.toml is pinned) so a new shell does not
# clone anything at startup.
# Clones must not be group/other-writable (compaudit would flag them and compinit
# would prompt), whatever the umask; chmod also fixes clones made under umask 002.
# Retry: network / DNS flakes.
(
  umask 022
  for i in 1 2 3; do
    sheldon lock && break
    [ "$i" = 3 ] && exit 1
    sleep 10
  done
)
chmod -R go-w "${XDG_DATA_HOME:-$HOME/.local/share}/sheldon"

# Agent skills ([skills] in ~/.config/mise/config.toml): mise install fetches them,
# but the links in skills.global_dirs point at a per-commit directory and only
# `mise skills sync` moves them. --prune drops links mise made for removed skills
# (links it did not make, e.g. orca's, are left alone).
mise skills sync --global --prune

# Claude Code CLI (self-updating; install once).
if ! command -v claude >/dev/null 2>&1 && [ ! -x "$HOME/.local/bin/claude" ]; then
  curl -fsSL https://claude.ai/install.sh | bash
fi

# Codex plugins (Claude Code declares its own in ~/.claude/settings.json). Both commands
# are safe to re-run. superpowers comes from its own repository because the
# official marketplace is missing until Codex has been started once.
codex plugin marketplace add obra/superpowers
codex plugin add superpowers@superpowers-dev
codex plugin marketplace add cathrynlavery/diagram-design
codex plugin add diagram-design@diagram-design
