#!/usr/bin/env bash
#
# Revert the in-session blur and remove the helper symlinks installed by
# install.sh. The GDM login-screen revert needs root, so it is only printed.
set -euo pipefail

BIN_DIR="${BIN_DIR:-$HOME/.local/bin}"

if [ -x "$BIN_DIR/fix-overview-blur.sh" ]; then
    "$BIN_DIR/fix-overview-blur.sh" --revert || true
else
    echo "warning: $BIN_DIR/fix-overview-blur.sh not found; skipping in-session revert" >&2
fi

for name in fix-overview-blur.sh set-gdm-blur.sh; do
    dst="$BIN_DIR/$name"
    if [ -L "$dst" ]; then
        rm -f "$dst"
        echo "removed symlink: $dst"
    fi
done

echo
echo "GDM login-screen blur revert (needs root):"
echo "  sudo $BIN_DIR/set-gdm-blur.sh --revert"
echo
echo "Backups created by install.sh were kept as *.bak-* next to the scripts."
