#!/bin/bash

# install dev containers CLI
echo "==> Installing Dev Containers CLI..."
npm install -g @devcontainers/cli

# settings.json only enables plugins; each machine still has to install them
echo "==> Installing Claude Code plugins from .claude/settings.json..."
PLUGIN_SETTINGS=".claude/settings.json"
# shortcut: handles url and repo sources without a ref; extend the filter before pinning one or using a local folder
{ jq -r '.extraKnownMarketplaces[].source | .url // .repo' "$PLUGIN_SETTINGS" || echo "WARNING: could not read marketplaces from $PLUGIN_SETTINGS" >&2; } |
  while read -r source; do
    claude plugin marketplace add "$source" </dev/null || echo "WARNING: could not add marketplace $source" >&2
  done
{ jq -r '.enabledPlugins | to_entries[] | select(.value) | .key' "$PLUGIN_SETTINGS" || echo "WARNING: could not read plugins from $PLUGIN_SETTINGS" >&2; } |
  while read -r plugin; do
    claude plugin install "$plugin" --scope project </dev/null || echo "WARNING: could not install plugin $plugin" >&2
  done

# Set up shell aliases
echo "==> Setting up shell aliases..."
cat >> ~/.bashrc <<'EOF'

# Claude Code aliases
alias clauded='claude --dangerously-skip-permissions'

EOF

# Temporary fix to use npx for claude code cache bug
# echo "alias claude='npx -y @anthropic-ai/claude-code'" >> ~/.bashrc
# shellcheck source=/dev/null
source ~/.bashrc