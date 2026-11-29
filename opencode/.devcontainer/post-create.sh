#!/bin/bash
set -euo pipefail

echo "==> Installing Dev Containers CLI..."
npm install -g @devcontainers/cli

echo "==> Setting up shell aliases..."
readonly ALIAS_LINE="alias opencoded='opencode --auto'"
for rc_file in ~/.bashrc ~/.zshrc; do
    touch "$rc_file"
    grep -qxF "$ALIAS_LINE" "$rc_file" || printf '\n# OpenCode aliases\n%s\n' "$ALIAS_LINE" >> "$rc_file"
done
