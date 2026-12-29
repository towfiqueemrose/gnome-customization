#!/usr/bin/env bash
#
# Colour the Wi-Fi status icons in the system foreground colour (#87b9fb).
#
# Why: Futuristic-Glass's network-wireless-signal-*-symbolic.svg files hardcode
#   <style id="current-color-scheme">.c{color:#fcfcfc}</style>
# and draw their signal arcs with stroke="currentColor". GNOME Shell's
# symbolic icon loader forces `fill: <foreground> !important` on SVG shapes,
# which colours filled paths but leaves the stroked arcs white. Replacing the
# hardcoded colour with #87b9fb makes the whole Wi-Fi icon (panel and Quick
# Settings) match the blue text colour in every signal state.
#
#   ~/.local/bin/fix-wifi-icons.sh             apply
#   ~/.local/bin/fix-wifi-icons.sh --revert    restore originals
set -euo pipefail

ACTION="${1:-apply}"
COLOR="${COLOR:-#87b9fb}"
ICON_THEME_NAME="${ICON_THEME_NAME:-$(gsettings get org.gnome.desktop.interface icon-theme 2>/dev/null | tr -d "'" || true)}"
ICON_THEME_NAME="${ICON_THEME_NAME:-Futuristic-Glass}"
ICON_THEME_DIR="${ICON_THEME_DIR:-$HOME/.local/share/icons/$ICON_THEME_NAME}"
SIZES=(16 22 24 32 48 scalable)
BAK_SUFFIX="bak-wifi"

if [ ! -d "$ICON_THEME_DIR/status" ]; then
    echo "wifi icons: icon theme directory not found, skipping: $ICON_THEME_DIR"
    exit 0
fi

if [ "$ACTION" = "--revert" ]; then
    count=0
    for size in "${SIZES[@]}"; do
        for bak in "$ICON_THEME_DIR/status/$size"/network-wireless-signal-*.svg."$BAK_SUFFIX"; do
            [ -e "$bak" ] || continue
            mv -f "$bak" "${bak%.$BAK_SUFFIX}"
            count=$((count + 1))
        done
    done
    gtk-update-icon-cache -f -t "$ICON_THEME_DIR" >/dev/null 2>&1 || true
    echo "wifi icons: restored $count original icon(s) in $ICON_THEME_DIR"
    echo "Log out and back in (or switch icon themes) if the running icon does not refresh."
    exit 0
fi

count=0
for size in "${SIZES[@]}"; do
    dest="$ICON_THEME_DIR/status/$size"
    [ -d "$dest" ] || continue
    for src in "$dest"/network-wireless-signal-*-symbolic.svg; do
        [ -e "$src" ] || continue
        [ -e "$src.$BAK_SUFFIX" ] || cp -p "$src" "$src.$BAK_SUFFIX"
        sed -i -E "s/\.c\{color:#[0-9a-fA-F]{3,8}\}/.c{color:$COLOR}/" "$src"
        count=$((count + 1))
    done
done

gtk-update-icon-cache -f -t "$ICON_THEME_DIR" >/dev/null 2>&1 || true
echo "wifi icons: set $count icon(s) to $COLOR in $ICON_THEME_DIR"
echo "Log out and back in (or switch icon themes) if the running icon does not refresh."
