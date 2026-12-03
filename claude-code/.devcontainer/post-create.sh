#!/bin/bash

# install dev containers CLI
echo "==> Installing Dev Containers CLI..."
npm install -g @devcontainers/cli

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