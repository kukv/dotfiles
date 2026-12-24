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

# herdr plugins: "<plugin_id> <repo>". Install dir layout differs across herdr
# versions, so ask herdr what is installed. kukv.github-dash (moved to the
# octoscope tool) and official.browser (deprecated upstream) no longer ship a
# plugin manifest and cannot be installed.
while read -r id repo; do
  herdr plugin list 2>/dev/null </dev/null | grep -q "^- $id " || herdr plugin install "$repo" --yes </dev/null
done <<'EOT'
herdr-file-viewer smarzban/herdr-file-viewer
EOT

# herdr's Claude Code integration: provides ~/.claude/hooks/herdr-agent-state.sh,
# which the SessionStart hook in home/dot_claude/settings.json calls. The
# installer also appends its own absolute-path copy of that hook to
# settings.json, so restore the deployed (repo-managed) settings afterwards.
if ! herdr integration status </dev/null 2>/dev/null | grep -q '^claude: current'; then
  settings="$HOME/.claude/settings.json"
  backup=$(mktemp)
  cp "$settings" "$backup"
  herdr integration install claude </dev/null
  cat "$backup" >"$settings"
  rm -f "$backup"
fi

# Claude Code CLI (self-updating; install once).
if ! command -v claude >/dev/null 2>&1 && [ ! -x "$HOME/.local/bin/claude" ]; then
  curl -fsSL https://claude.ai/install.sh | bash
fi
