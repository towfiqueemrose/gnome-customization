#!/usr/bin/env bash
#
# Make the panel battery icon truly dynamic (charge level + charging bolt)
# while keeping every pixel in the system foreground colour (#87b9fb).
#
# Why: GNOME Shell's St.IconInfo.load_symbolic_svg() injects
#   rect,path,ellipse,circle,polygon { fill: <foreground> !important; }
# into every symbolic icon. The Futuristic-Glass battery icons used separate
# stroked outline / fill / bolt elements, so they all collapsed into one flat
# blue rectangle — no level, no charging bolt.
#
# Adwaita's battery-level-* icons are built from compound even-odd paths with
# cutouts, which survive that forced fill. Copying them into Futuristic-Glass
# and turning the "success" fill bar into a dimmer (opacity 0.45) blue bar
# gives: bright #87b9fb frame + bolt, dimmer #87b9fb charge-level bar, and
# transparent empty space. GNOME Shell already picks
#   battery-level-<10% step>[-charging|-plugged-in]-symbolic (or
#   battery-level-100-charged-symbolic when full/charging at 100%)
# from UPower, so 100%, 75% -> 70%, 50%, charging, etc. all update live.
# The 100-charged icon intentionally keeps Adwaita's charging bolt so a
# plugged-in/full battery is distinguishable from an unplugged full one.
#
#   ~/.local/bin/fix-battery-icons.sh             apply
#   ~/.local/bin/fix-battery-icons.sh --revert    restore originals
set -euo pipefail

ACTION="${1:-apply}"
ADWAITA_DIR="${ADWAITA_DIR:-/usr/share/icons/Adwaita/symbolic/status}"
ICON_THEME_NAME="${ICON_THEME_NAME:-$(gsettings get org.gnome.desktop.interface icon-theme 2>/dev/null | tr -d "'" || true)}"
ICON_THEME_NAME="${ICON_THEME_NAME:-Futuristic-Glass}"
ICON_THEME_DIR="${ICON_THEME_DIR:-$HOME/.local/share/icons/$ICON_THEME_NAME}"
SIZES=(16 22 24 32 48 scalable)
BAK_SUFFIX="bak-battery"

if [ ! -d "$ICON_THEME_DIR/status" ]; then
    echo "battery icons: icon theme directory not found, skipping: $ICON_THEME_DIR"
    exit 0
fi

if [ "$ACTION" = "--revert" ]; then
    count=0
    for size in "${SIZES[@]}"; do
        for bak in "$ICON_THEME_DIR/status/$size"/battery-level-*.svg."$BAK_SUFFIX"; do
            [ -e "$bak" ] || continue
            mv -f "$bak" "${bak%.$BAK_SUFFIX}"
            count=$((count + 1))
        done
    done
    gtk-update-icon-cache -f -t "$ICON_THEME_DIR" >/dev/null 2>&1 || true
    echo "battery icons: restored $count original icon(s) in $ICON_THEME_DIR"
    echo "Log out and back in (or restart GNOME Shell) to refresh the panel icon."
    exit 0
fi

[ -d "$ADWAITA_DIR" ] || { echo "battery icons: $ADWAITA_DIR not found" >&2; exit 1; }

count=0
for size in "${SIZES[@]}"; do
    dest="$ICON_THEME_DIR/status/$size"
    [ -d "$dest" ] || continue
    for src in "$ADWAITA_DIR"/battery-level-*.svg; do
        name="$(basename "$src")"
        dst="$dest/$name"
        [ -e "$dst" ] && [ ! -e "$dst.$BAK_SUFFIX" ] && cp -p "$dst" "$dst.$BAK_SUFFIX"
        if [ "$size" = scalable ]; then
            sed -e 's/ class="success"/ opacity="0.45"/g' \
                -e 's/ width="[^"]*" height="[^"]*"//' \
                "$src" > "$dst"
        else
            sed -e 's/ class="success"/ opacity="0.45"/g' \
                -e "s/width=\"16px\" height=\"16px\"/width=\"$size\" height=\"$size\"/" \
                -e "s/width=\"16\" height=\"16\"/width=\"$size\" height=\"$size\"/" \
                "$src" > "$dst"
        fi
        count=$((count + 1))
    done
    # Futuristic-Glass has a 100%-charging name that Adwaita does not; map it
    # onto Adwaita's 100-charged (full battery + bolt) so it is never a blob.
    src="$ADWAITA_DIR/battery-level-100-charged-symbolic.svg"
    name="battery-level-100-charging-symbolic.svg"
    dst="$dest/$name"
    if [ -e "$dst" ]; then
        [ ! -e "$dst.$BAK_SUFFIX" ] && cp -p "$dst" "$dst.$BAK_SUFFIX"
        if [ "$size" = scalable ]; then
            sed -e 's/ class="success"/ opacity="0.45"/g' \
                -e 's/ width="[^"]*" height="[^"]*"//' \
                "$src" > "$dst"
        else
            sed -e 's/ class="success"/ opacity="0.45"/g' \
                -e "s/width=\"16px\" height=\"16px\"/width=\"$size\" height=\"$size\"/" \
                -e "s/width=\"16\" height=\"16\"/width=\"$size\" height=\"$size\"/" \
                "$src" > "$dst"
        fi
        count=$((count + 1))
    fi
done

gtk-update-icon-cache -f -t "$ICON_THEME_DIR" >/dev/null 2>&1 || true
echo "battery icons: updated $count dynamic symbolic icon(s) in $ICON_THEME_DIR"
echo "Log out and back in (or restart GNOME Shell) if the running panel icon does not refresh immediately."
