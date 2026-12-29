#!/usr/bin/env bash
#
# Install the GNOME blur customizations from this repository.
#
#   ./install.sh
#
# It symlinks the helper scripts into ~/.local/bin and applies the in-session
# blur settings. The GDM login-screen part needs root, so it is only printed.
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BIN_DIR="${BIN_DIR:-$HOME/.local/bin}"
mkdir -p "$BIN_DIR"

backup_and_link() {
    local src="$1" dst="$2"
    chmod +x "$src"
    if [ -L "$dst" ] && [ "$(readlink -f "$dst")" = "$(readlink -f "$src")" ]; then
        echo "already linked: $dst"
        return 0
    fi
    if [ -e "$dst" ] || [ -L "$dst" ]; then
        local bak="$dst.bak-$(date +%Y%m%d-%H%M%S)"
        mv -f "$dst" "$bak"
        echo "backup: $bak"
    fi
    ln -s "$src" "$dst"
    echo "linked: $dst -> $src"
}

backup_and_link "$REPO_DIR/blur/bin/fix-overview-blur.sh" "$BIN_DIR/fix-overview-blur.sh"
backup_and_link "$REPO_DIR/blur/bin/set-gdm-blur.sh" "$BIN_DIR/set-gdm-blur.sh"
backup_and_link "$REPO_DIR/font-color/bin/apply-font-color.sh" "$BIN_DIR/apply-font-color.sh"
backup_and_link "$REPO_DIR/font-color/bin/fix-battery-icons.sh" "$BIN_DIR/fix-battery-icons.sh"
backup_and_link "$REPO_DIR/font-color/bin/fix-wifi-icons.sh" "$BIN_DIR/fix-wifi-icons.sh"

echo
echo "Applying in-session blur (overview, lock-screen, panel, apps, Quick Settings)..."
"$BIN_DIR/fix-overview-blur.sh"

echo
echo "Applying the lavender text colour (GTK, GNOME Shell, terminals)..."
"$BIN_DIR/apply-font-color.sh" --no-gdm

echo
echo "Applying dynamic battery icons (charge level + charging state)..."
"$BIN_DIR/fix-battery-icons.sh"

echo
echo "Applying blue Wi-Fi status icons..."
"$BIN_DIR/fix-wifi-icons.sh"

echo
echo "Next steps:"
echo "  1. Wallpaper (only needed for the GDM login screen):"
echo "       ~/.local/share/backgrounds/nebula-glass/nebula-1920x1080.png"
echo "  2. GDM login-screen blur:"
echo "       sudo $BIN_DIR/set-gdm-blur.sh"
echo "  3. GDM login-screen purple text (after step 2):"
echo "       sudo $BIN_DIR/apply-font-color.sh --gdm"
echo "  4. Log out and back in so the Wayland theme CSS reloads."
