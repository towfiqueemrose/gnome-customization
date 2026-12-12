#!/usr/bin/env bash
#
# Set the GDM login-screen background to a blurred copy of the Nebula
# wallpaper (the logout / reboot screen), and revert it again.
#
# GDM 51 does not draw the desktop wallpaper by itself: in greeter mode it
# shows a plain dark stage. So this installs a tiny GDM-only GNOME Shell
# extension that draws the blurred image, plus a GDM dconf background entry
# that the extension reads.
#
# The in-session lock screen (Super+L) is separate and handled by Blur My
# Shell; this script only touches the login/greeter screen.
#
# Usage:
#   sudo set-gdm-blur.sh            # apply
#   sudo set-gdm-blur.sh --revert   # restore the stock GDM screen
#
set -euo pipefail

# sudo resets HOME to /root, so use the invoking user's home for the source
# images. Both can also be overridden from the environment.
INVOKER_HOME="$HOME"
if [ -n "${SUDO_USER:-}" ]; then
    INVOKER_HOME="$(getent passwd "$SUDO_USER" | cut -d: -f6)"
    [ -n "$INVOKER_HOME" ] || INVOKER_HOME="$HOME"
fi
WALL_DIR="$INVOKER_HOME/.local/share/backgrounds/nebula-glass"
ORIG="${ORIG:-$WALL_DIR/nebula-1920x1080.png}"
FALLBACK="${FALLBACK:-$WALL_DIR/nebula-blur-1920x1080.png}"
DEST_DIR="/usr/share/backgrounds/nebula-glass"
DEST="$DEST_DIR/nebula-blur-1920x1080.png"
CONF="/etc/dconf/db/gdm.d/00-nebula-background"
EXT_DIR="/usr/share/gnome-shell/extensions/nebula-gdm-bg@local"

if [ "$(id -u)" -ne 0 ]; then
    echo "ERROR: root lagbe. Run: sudo $0 $*" >&2
    exit 1
fi

if [ "${1:-}" = "--revert" ]; then
    rm -f "$CONF" "$DEST"
    rm -rf "$EXT_DIR"
    dconf update
    echo "GDM background reverted. Stock login screen returns on next logout/reboot."
    exit 0
fi

tmp=""
cleanup() { [ -n "$tmp" ] && rm -f "$tmp"; }
trap cleanup EXIT

if command -v magick >/dev/null 2>&1 && [ -f "$ORIG" ]; then
    tmp="$(mktemp /tmp/nebula-gdm-blur-XXXXXX.png)"
    # Frosted blur + slight dim, similar to the Super+L lock screen.
    magick "$ORIG" -blur 0x22 -modulate 85,100,100 "$tmp"
elif [ -f "$FALLBACK" ]; then
    tmp="$FALLBACK"
else
    echo "ERROR: neither ImageMagick nor a pre-blurred image is available." >&2
    exit 1
fi

install -d -m 755 "$DEST_DIR"
install -m 644 "$tmp" "$DEST"

# --- GDM-only shell extension ----------------------------------------------
install -d -m 755 "$EXT_DIR"

cat > "$EXT_DIR/metadata.json" <<'EOF'
{
  "uuid": "nebula-gdm-bg@local",
  "name": "Nebula GDM Background",
  "description": "Draws the blurred Nebula wallpaper behind the GDM login screen.",
  "shell-version": ["51"],
  "session-modes": ["gdm"],
  "version": 1
}
EOF

cat > "$EXT_DIR/extension.js" <<'EOF'
import {Extension} from 'resource:///org/gnome/shell/extensions/extension.js';
import * as Main from 'resource:///org/gnome/shell/ui/main.js';
import * as Background from 'resource:///org/gnome/shell/ui/background.js';

const BACKGROUND_SCHEMA = 'org.gnome.desktop.background';

export default class NebulaGdmBackground extends Extension {
    enable() {
        this._manager = null;
        this._startupId = 0;

        // Extensions initialise before the primary monitor is known, so
        // primaryIndex is still -1 here. Wait for the greeter's startup.
        this._startupId = Main.layoutManager.connect('startup-prepared',
            () => this._create());

        // In case the startup signal already fired.
        if (Main.layoutManager.primaryIndex >= 0)
            this._create();
    }

    _create() {
        if (this._manager)
            return;

        // The greeter puts the login dialog inside screenShield._lockDialogGroup,
        // which has an opaque theme background. Add our wallpaper as its first
        // child so it paints above that background but below the login dialog.
        const container = Main.screenShield?._lockDialogGroup;
        const monitorIndex = Main.layoutManager.primaryIndex;
        if (!container || monitorIndex < 0)
            return;

        // Never let a JS failure disable the extension: the gdm.css layer is
        // the primary background, this is only a second copy on top.
        try {
            this._manager = new Background.BackgroundManager({
                container,
                monitorIndex,
                settingsSchema: BACKGROUND_SCHEMA,
            });
            try {
                // Slightly brighter than the shell's default 0.5.
                this._manager.backgroundActor.content.brightness = 0.7;
            } catch (e) {
                logError(e, 'nebula-gdm-bg: could not set brightness');
            }
        } catch (e) {
            logError(e, 'nebula-gdm-bg: could not create background');
            this._manager = null;
        }
    }

    disable() {
        if (this._startupId) {
            Main.layoutManager.disconnect(this._startupId);
            this._startupId = 0;
        }
        this._manager?.destroy();
        this._manager = null;
    }
}
EOF

# CSS layer: this alone already paints the blurred wallpaper behind the login
# dialog, even if the JS part is skipped for any reason. GNOME Shell loads
# <session-mode>.css from extension directories, so this applies to GDM only.
# Keep a font-colour block from font-color/apply-font-color.sh --gdm, so
# re-running this script does not undo the purple login text.
FONT_BLOCK=""
if [ -f "$EXT_DIR/gdm.css" ]; then
    FONT_BLOCK="$(perl -0777 -ne 'print "$1\n" if /(\/\* >>> font-color >>> \*\/.*?\/\* <<< font-color <<< \*\/)/s' "$EXT_DIR/gdm.css")"
fi
cat > "$EXT_DIR/gdm.css" <<EOF
#lockDialogGroup {
  background-image: url("file://$DEST");
  background-size: cover;
  background-color: #000000;
}
EOF
if [ -n "$FONT_BLOCK" ]; then
    printf '\n%s\n' "$FONT_BLOCK" >> "$EXT_DIR/gdm.css"
    echo "Preserved GDM font-colour block."
fi

chmod 644 "$EXT_DIR/metadata.json" "$EXT_DIR/extension.js" "$EXT_DIR/gdm.css"

# --- dconf for the greeter --------------------------------------------------
cat > "$CONF" <<EOF
[org/gnome/desktop/background]
picture-options='zoom'
picture-uri='file://$DEST'
picture-uri-dark='file://$DEST'
primary-color='#000000000000'
secondary-color='#000000000000'
color-shading-type='solid'

[org/gnome/shell]
enabled-extensions=['nebula-gdm-bg@local']
EOF
chmod 644 "$CONF"

dconf update

echo "GDM login background set to: $DEST"
echo "GDM extension installed: $EXT_DIR"
echo "Log out or reboot to see it."
