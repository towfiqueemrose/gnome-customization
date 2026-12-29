#!/usr/bin/env bash
#
# Revert the in-session blur and remove the helper symlinks installed by
# install.sh. The GDM login-screen revert needs root, so it is only printed.
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BIN_DIR="${BIN_DIR:-$HOME/.local/bin}"

# Font colour first: its shell-theme backup was taken after the blur patch,
# so restoring it keeps the #overviewGroup change for the blur revert below.
if [ -x "$BIN_DIR/apply-font-color.sh" ]; then
    "$BIN_DIR/apply-font-color.sh" --revert || true
else
    echo "warning: $BIN_DIR/apply-font-color.sh not found; skipping text-colour revert" >&2
fi

if [ -x "$BIN_DIR/fix-battery-icons.sh" ]; then
    "$BIN_DIR/fix-battery-icons.sh" --revert || true
else
    echo "warning: $BIN_DIR/fix-battery-icons.sh not found; skipping battery-icon revert" >&2
fi

if [ -x "$BIN_DIR/fix-wifi-icons.sh" ]; then
    "$BIN_DIR/fix-wifi-icons.sh" --revert || true
else
    echo "warning: $BIN_DIR/fix-wifi-icons.sh not found; skipping Wi-Fi-icon revert" >&2
fi

if [ -x "$BIN_DIR/fix-overview-blur.sh" ]; then
    "$BIN_DIR/fix-overview-blur.sh" --revert || true
else
    echo "warning: $BIN_DIR/fix-overview-blur.sh not found; skipping in-session revert" >&2
fi

for name in fix-overview-blur.sh set-gdm-blur.sh apply-font-color.sh fix-battery-icons.sh fix-wifi-icons.sh; do
    dst="$BIN_DIR/$name"
    if [ -L "$dst" ]; then
        rm -f "$dst"
        echo "removed symlink: $dst"
    fi
done

echo
echo "GDM login-screen text revert (needs root):"
echo "  sudo $REPO_DIR/font-color/bin/apply-font-color.sh --revert-gdm"
echo "GDM login-screen blur revert (needs root):"
echo "  sudo $REPO_DIR/blur/bin/set-gdm-blur.sh --revert"
echo
echo "Backups created by install.sh were kept as *.bak-* next to the scripts."
