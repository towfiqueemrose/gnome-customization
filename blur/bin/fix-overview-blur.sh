#!/usr/bin/env bash
#
# Re-apply the Nebula-Glass + Blur My Shell overview + lock-screen blur setup.
#
# Use this after a Nebula-Glass theme update/reinstall (which overwrites
# gnome-shell.css) or after a dconf reset.
#
# Usage:
#   fix-overview-blur.sh            # apply / re-apply
#   fix-overview-blur.sh --revert   # back to the original opaque overview
#
# Notes:
#   * This enables the overview blur, the lock-screen blur, the app-window
#     blur (Files, Settings, Ptyxis, kitty, with a softer app-only pipeline)
#     and the shell pop-up blur (with a brighter, clearer glass pipeline for
#     Quick Settings / calendar / notifications).
#     The top panel gets a dark glass blur (radius $PANEL_BLUR_RADIUS, much
#     softer than the default 30) so the lavender text stays readable. Dock
#     blur stays off on purpose. To blur the dock
#     too:
#       gsettings set org.gnome.shell.extensions.blur-my-shell.dash-to-dock blur true
#   * App-window blur makes the window translucent and shows the blurred
#     wallpaper behind it. It is not a live backdrop blur of the windows
#     behind it (GNOME Wayland cannot do that).
#   * The lock-screen blur is applied by Blur My Shell on top of the built-in
#     GNOME lock-screen blur; it needs no CSS change and no logout.
#   * On Wayland the overview theme CSS change needs a logout/login to take
#     effect.
#
set -euo pipefail

# Resolve symlinks so the script finds blur/extensions/ when run from
# ~/.local/bin (install.sh symlinks it there).
SCRIPT_PATH="$(readlink -f "${BASH_SOURCE[0]}")"
REPO_DIR="$(cd "$(dirname "$SCRIPT_PATH")/../.." && pwd)"

# Override for another theme/location: THEME_DIR=... ./fix-overview-blur.sh
THEME_DIR="${THEME_DIR:-$HOME/.themes/Nebula-Glass/gnome-shell}"
CSS="$THEME_DIR/gnome-shell.css"
UUID="blur-my-shell@aunetx"
ORIGINAL_BG="#222226"

# Local shell extension that softens GNOME Shell 51's radial modal-dialog
# dimming (Power Off / Log Out) so the wallpaper behind the dialog is not
# almost black. It is installed into the user extensions directory and
# enabled; a new extension is picked up on the next login.
DIALOG_EXT_UUID="nebula-soft-dialogs@local"
DIALOG_EXT_SRC="${DIALOG_EXT_SRC:-$REPO_DIR/blur/extensions/$DIALOG_EXT_UUID}"
DIALOG_EXT_DST="${XDG_DATA_HOME:-$HOME/.local/share}/gnome-shell/extensions/$DIALOG_EXT_UUID"

# App windows that get the translucent + blurred-wallpaper look.
APPS_WHITELIST="['org.gnome.Nautilus', 'org.gnome.Settings', 'gnome-control-center', 'org.gnome.Ptyxis', 'kitty']"
# 255 = fully opaque, lower = more transparent (text gets fainter).
APPS_OPACITY=200
# Dedicated app-only pipeline so a softer blur here does not change the
# overview/lock-screen/pop-up blur. Radius is the dual-kawase blur radius.
APPS_PIPELINE_ID="pipeline_apps_soft"
APPS_PIPELINE_NAME="Soft (apps)"
APPS_BLUR_RADIUS=18

# Shell pop-ups (Quick Settings, calendar, notifications, menus...) get a
# brighter, clearer glass: softer blur, lifted brightness, a little saturation
# and a hint of grain to avoid banding. POPUP_STYLE=0 selects the light
# translucent controls (dark text/icons) in Blur My Shell 80+, so inactive
# tiles stay readable on bright/white wallpapers instead of white-on-white.
POPUP_PIPELINE_ID="pipeline_popup_glass"
POPUP_PIPELINE_NAME="Brighter Glass (popups)"
POPUP_BLUR_RADIUS=26
POPUP_BRIGHTNESS=1.0
POPUP_BRIGHTNESS_SHIFT=0.07   # lifts dark backdrops so the glass reads brighter
POPUP_SATURATION=1.12
POPUP_NOISE=0.03
POPUP_STYLE=0

# Top panel: a dark glass strip. Radius 14 is roughly half of the default 30
# so the wallpaper stays recognisable behind the panel. PANEL_STYLE=2 is
# Blur My Shell's "dark panel" (a translucent near-black overlay on top of the
# blur), which makes the lavender text readable over bright wallpapers.
# Brightness < 1 darkens the blurred backdrop itself (1.0 = blur only).
PANEL_PIPELINE_ID="pipeline_panel_soft"
PANEL_PIPELINE_NAME="Soft (panel)"
PANEL_BLUR_RADIUS=14
PANEL_BRIGHTNESS=0.45
PANEL_STYLE=2

# --- Locate the extension's GSettings schema --------------------------------
SCHEMA_DIR=""
for d in \
    "$HOME/.local/share/gnome-shell/extensions/$UUID/schemas" \
    "/usr/local/share/gnome-shell/extensions/$UUID/schemas" \
    "/usr/share/gnome-shell/extensions/$UUID/schemas"; do
    if [ -f "$d/gschemas.compiled" ]; then
        SCHEMA_DIR="$d"
        break
    fi
done

EXT_DIR=""
if [ -n "$SCHEMA_DIR" ]; then
    EXT_DIR="${SCHEMA_DIR%/schemas}"
fi

gs() {
    if [ -n "$SCHEMA_DIR" ]; then
        GSETTINGS_SCHEMA_DIR="$SCHEMA_DIR" gsettings "$@"
    else
        gsettings "$@"
    fi
}

# Adds/removes a custom Blur My Shell pipeline and points one component
# (applications/popup) at it. Uses Blur My Shell's own pack/unpack helpers so
# every other pipeline stays untouched.
#
#   bms_pipeline <apply|remove> <target> <id> <name> <effects-json>
bms_pipeline() {
    local action="$1" target="$2" id="$3" name="$4" effects="$5"
    if [ -z "$EXT_DIR" ] || [ ! -f "$EXT_DIR/settings/pipeline_settings.js" ]; then
        echo "WARNING: cannot find Blur My Shell pipeline helpers; skipping." >&2
        return 0
    fi
    local tmp
    tmp=$(mktemp --suffix=.js)
    cat > "$tmp" <<'JS'
import Gio from 'gi://Gio';
import GLib from 'gi://GLib';
import { unpack_pipelines, pack_pipelines } from '__PIPELINE_SETTINGS__';

const action = GLib.getenv('BMS_PIPELINE_ACTION');
const target_name = GLib.getenv('BMS_PIPELINE_TARGET');
const id = GLib.getenv('BMS_PIPELINE_ID');
const fallback = GLib.getenv('BMS_PIPELINE_FALLBACK') || 'pipeline_default';
const settings = Gio.Settings.new('org.gnome.shell.extensions.blur-my-shell');
const target = Gio.Settings.new(
    `org.gnome.shell.extensions.blur-my-shell.${target_name}`
);
const pipelines = unpack_pipelines(settings.get_value('pipelines'));

if (action === 'apply') {
    pipelines[id] = {
        name: GLib.getenv('BMS_PIPELINE_NAME'),
        effects: JSON.parse(GLib.getenv('BMS_PIPELINE_EFFECTS')),
    };
    settings.set_value('pipelines', pack_pipelines(pipelines));
    Gio.Settings.sync();
    // Give the running shell a moment to register the new pipeline before
    // pointing the component at it.
    GLib.usleep(400000);
    target.set_string('pipeline', id);
    Gio.Settings.sync();
} else {
    if (target.get_string('pipeline') === id)
        target.set_string('pipeline', fallback);
    Gio.Settings.sync();
    if (Object.hasOwn(pipelines, id)) {
        delete pipelines[id];
        settings.set_value('pipelines', pack_pipelines(pipelines));
        Gio.Settings.sync();
    }
}
print(`[bms-pipeline] ${action} ${id}`);
JS
    sed -i "s#__PIPELINE_SETTINGS__#file://${EXT_DIR}/settings/pipeline_settings.js#" "$tmp"
    GSETTINGS_SCHEMA_DIR="$SCHEMA_DIR" \
    BMS_PIPELINE_ACTION="$action" \
    BMS_PIPELINE_TARGET="$target" \
    BMS_PIPELINE_ID="$id" \
    BMS_PIPELINE_NAME="$name" \
    BMS_PIPELINE_EFFECTS="$effects" \
    BMS_PIPELINE_FALLBACK="pipeline_default" \
        gjs -m "$tmp"
    rm -f "$tmp"
}

apps_pipeline() { # apply | remove
    bms_pipeline "${1:?}" applications \
        "$APPS_PIPELINE_ID" "$APPS_PIPELINE_NAME" \
        "[{\"type\":\"dual_kawase_blur\",\"id\":\"effect_apps_soft_blur\",\"params\":{\"unscaled_radius\":$APPS_BLUR_RADIUS,\"brightness\":0.6}}]"
}

popup_pipeline() { # apply | remove
    bms_pipeline "${1:?}" popup \
        "$POPUP_PIPELINE_ID" "$POPUP_PIPELINE_NAME" \
        "[{\"type\":\"dual_kawase_blur\",\"id\":\"effect_popup_glass_blur\",\"params\":{\"unscaled_radius\":$POPUP_BLUR_RADIUS,\"brightness\":$POPUP_BRIGHTNESS}},{\"type\":\"luminosity\",\"id\":\"effect_popup_glass_luminosity\",\"params\":{\"saturation_multiplicator\":$POPUP_SATURATION,\"brightness_shift\":$POPUP_BRIGHTNESS_SHIFT}},{\"type\":\"noise\",\"id\":\"effect_popup_glass_noise\",\"params\":{\"noise\":$POPUP_NOISE,\"lightness\":0.5}}]"
}

panel_pipeline() { # apply | remove
    bms_pipeline "${1:?}" panel \
        "$PANEL_PIPELINE_ID" "$PANEL_PIPELINE_NAME" \
        "[{\"type\":\"dual_kawase_blur\",\"id\":\"effect_panel_soft_blur\",\"params\":{\"unscaled_radius\":$PANEL_BLUR_RADIUS,\"brightness\":$PANEL_BRIGHTNESS}}]"
}

# Add/remove a UUID from org.gnome.shell enabled-extensions without needing
# gnome-extensions to already know about a freshly installed extension.
set_enabled_extension() { # add | remove <uuid>
    python3 - "$1" "$2" <<'PY'
import ast
import subprocess
import sys

action, uuid = sys.argv[1:3]
out = subprocess.check_output(
    ['gsettings', 'get', 'org.gnome.shell', 'enabled-extensions'],
    text=True,
).strip()
if out.startswith('@as '):
    out = out[4:]
items = list(ast.literal_eval(out))
if action == 'add':
    if uuid in items:
        raise SystemExit(0)
    items.append(uuid)
elif action == 'remove':
    if uuid not in items:
        raise SystemExit(0)
    items = [item for item in items if item != uuid]
else:
    raise SystemExit(f'unknown action: {action}')
value = '[' + ', '.join(repr(item) for item in items) + ']'
subprocess.check_call(
    ['gsettings', 'set', 'org.gnome.shell', 'enabled-extensions', value]
)
PY
}

install_dialog_extension() {
    if [ ! -f "$DIALOG_EXT_SRC/extension.js" ] || [ ! -f "$DIALOG_EXT_SRC/metadata.json" ]; then
        echo "WARNING: soft-dialog-dim extension not found at $DIALOG_EXT_SRC; skipping." >&2
        return 0
    fi
    mkdir -p "$DIALOG_EXT_DST"
    install -m 0644 "$DIALOG_EXT_SRC/extension.js" "$DIALOG_EXT_DST/extension.js"
    install -m 0644 "$DIALOG_EXT_SRC/metadata.json" "$DIALOG_EXT_DST/metadata.json"
    set_enabled_extension add "$DIALOG_EXT_UUID"
    gnome-extensions enable "$DIALOG_EXT_UUID" 2>/dev/null || true
    echo "Installed soft dialog dimming extension: $DIALOG_EXT_UUID"
}

remove_dialog_extension() {
    gnome-extensions disable "$DIALOG_EXT_UUID" 2>/dev/null || true
    set_enabled_extension remove "$DIALOG_EXT_UUID" 2>/dev/null || true
    if [ -d "$DIALOG_EXT_DST" ]; then
        rm -rf "$DIALOG_EXT_DST"
        echo "Removed soft dialog dimming extension: $DIALOG_EXT_UUID"
    fi
}

backup_css() {
    cp -a "$CSS" "$CSS.bak-$(date +%Y%m%d-%H%M%S)"
}

set_overview_bg() { # $1 = color value (e.g. transparent or #222226)
    local value="$1"
    perl -0777 -pi -e \
        "s/(#overviewGroup\\s*\\{[^}]*background-color:\\s*)[^;]+(\\s*;)/\${1}${value}\${2}/s" \
        "$CSS"
}

overview_bg() {
    perl -0777 -ne \
        'if (/#overviewGroup\s*\{[^}]*background-color:\s*([^;]+?)\s*;/s) { print "$1\n" }' \
        "$CSS"
}

if [ ! -f "$CSS" ]; then
    echo "ERROR: theme stylesheet not found: $CSS" >&2
    exit 1
fi

if [ -z "$SCHEMA_DIR" ]; then
    echo "WARNING: Blur My Shell schemas not found; gsettings may fail." >&2
fi

# --- Revert ----------------------------------------------------------------
if [ "${1:-}" = "--revert" ]; then
    echo "Reverting overview blur..."
    backup_css
    set_overview_bg "$ORIGINAL_BG"
    gnome-extensions disable "$UUID" 2>/dev/null || true
    gs set org.gnome.shell.extensions.blur-my-shell.overview blur false 2>/dev/null || true
    gs set org.gnome.shell.extensions.blur-my-shell.lockscreen blur false 2>/dev/null || true
    gs set org.gnome.shell.extensions.blur-my-shell.applications blur false 2>/dev/null || true
    gs set org.gnome.shell.extensions.blur-my-shell.applications static-blur false 2>/dev/null || true
    gs set org.gnome.shell.extensions.blur-my-shell.applications blur-menus false 2>/dev/null || true
    gs set org.gnome.shell.extensions.blur-my-shell.applications whitelist "[]" 2>/dev/null || true
    apps_pipeline remove 2>/dev/null || true
    popup_pipeline remove 2>/dev/null || true
    gs set org.gnome.shell.extensions.blur-my-shell.popup style-popup 3 2>/dev/null || true
    gs set org.gnome.shell.extensions.blur-my-shell.panel blur false 2>/dev/null || true
    gs set org.gnome.shell.extensions.blur-my-shell.panel style-panel 4 2>/dev/null || true
    gs set org.gnome.shell.extensions.blur-my-shell.panel static-blur true 2>/dev/null || true
    panel_pipeline remove 2>/dev/null || true
    remove_dialog_extension
    echo "  #overviewGroup -> $ORIGINAL_BG"
    echo "  applications.blur -> false (app windows opaque again)"
    echo "  panel.blur -> false (plain top bar again)"
    echo "  Blur My Shell disabled (stock GNOME lock-screen blur returns)"
    echo "Log out and back in to see the original look."
    exit 0
fi

# --- Apply -----------------------------------------------------------------
current_bg=$(overview_bg || true)
if [ "$current_bg" = "transparent" ]; then
    echo "Theme already has #overviewGroup transparent - skipping CSS edit."
elif [ "$current_bg" = "$ORIGINAL_BG" ]; then
    backup_css
    set_overview_bg "transparent"
    echo "Patched theme: #overviewGroup $ORIGINAL_BG -> transparent"
    echo "  backup: $(ls -1t "$CSS".bak-* | head -1)"
else
    echo "WARNING: unexpected #overviewGroup background '$current_bg'; editing anyway." >&2
    backup_css
    set_overview_bg "transparent"
    echo "Patched theme: #overviewGroup -> transparent"
fi

echo "Applying Blur My Shell settings..."
gs set org.gnome.shell.extensions.blur-my-shell.overview blur true
gs set org.gnome.shell.extensions.blur-my-shell.overview style-components 3
gs set org.gnome.shell.extensions.blur-my-shell.lockscreen blur true
gs set org.gnome.shell.extensions.blur-my-shell.lockscreen pipeline 'pipeline_default'
gs set org.gnome.shell.extensions.blur-my-shell power-saver false
gs set org.gnome.shell.extensions.blur-my-shell.dash-to-dock blur false

# --- Top panel: dark glass -------------------------------------------------
# Dynamic (not static) blur so a maximized window under the panel is blurred
# too; a static blurred wallpaper would look wrong over fullscreen apps.
gs set org.gnome.shell.extensions.blur-my-shell.panel blur true
gs set org.gnome.shell.extensions.blur-my-shell.panel static-blur false
gs set org.gnome.shell.extensions.blur-my-shell.panel pipeline-auto-mode false
gs set org.gnome.shell.extensions.blur-my-shell.panel unblur-in-overview true
gs set org.gnome.shell.extensions.blur-my-shell.panel style-panel "$PANEL_STYLE"
gs set org.gnome.shell.extensions.blur-my-shell.panel override-background true
panel_pipeline apply

# --- Application windows: Files, Settings, terminals ------------------------
echo "Applying application + pop-up blur settings..."
gs set org.gnome.shell.extensions.blur-my-shell.applications blur true
gs set org.gnome.shell.extensions.blur-my-shell.applications enable-all false
gs set org.gnome.shell.extensions.blur-my-shell.applications whitelist "$APPS_WHITELIST"
gs set org.gnome.shell.extensions.blur-my-shell.applications dynamic-opacity false
gs set org.gnome.shell.extensions.blur-my-shell.applications opacity "$APPS_OPACITY"
gs set org.gnome.shell.extensions.blur-my-shell.applications blur-menus true
gs set org.gnome.shell.extensions.blur-my-shell.applications unblur-when-fullscreen true
gs set org.gnome.shell.extensions.blur-my-shell.applications corner-radius 12
gs set org.gnome.shell.extensions.blur-my-shell.applications pipeline-auto-mode false
# Static blur = blur the wallpaper copy, never the windows stacked behind.
gs set org.gnome.shell.extensions.blur-my-shell.applications static-blur true

# Softer, app-only blur pipeline (radius $APPS_BLUR_RADIUS instead of 30).
apps_pipeline apply

# Shell pop-ups (Quick Settings, calendar, notifications, dialogs, OSD...).
gs set org.gnome.shell.extensions.blur-my-shell.popup blur true
gs set org.gnome.shell.extensions.blur-my-shell.popup blur-quick-settings true
gs set org.gnome.shell.extensions.blur-my-shell.popup blur-calendar true
gs set org.gnome.shell.extensions.blur-my-shell.popup blur-notifications true
gs set org.gnome.shell.extensions.blur-my-shell.popup blur-dialogs true
gs set org.gnome.shell.extensions.blur-my-shell.popup override-background true
gs set org.gnome.shell.extensions.blur-my-shell.popup preserve-shell-theme false
# Brighter clear glass: light translucent controls (dark text/icons) so
# inactive Quick Settings tiles never turn white-on-white on bright wallpapers.
gs set org.gnome.shell.extensions.blur-my-shell.popup style-popup "$POPUP_STYLE"

# Dedicated pop-up pipeline (radius $POPUP_BLUR_RADIUS, lifted brightness,
# slight saturation + grain).
popup_pipeline apply

gnome-extensions enable "$UUID" 2>/dev/null || true

# Soften GNOME Shell 51's radial modal-dialog vignette (Power Off / Log Out)
# so the background stays visible instead of turning almost black.
install_dialog_extension

echo
echo "Current state:"
gnome-extensions info "$UUID" 2>/dev/null | grep -E "Enabled|State" || true
echo "  overview.blur             = $(gs get org.gnome.shell.extensions.blur-my-shell.overview blur 2>/dev/null || echo '?')"
echo "  overview.style-components = $(gs get org.gnome.shell.extensions.blur-my-shell.overview style-components 2>/dev/null || echo '?')"
echo "  lockscreen.blur           = $(gs get org.gnome.shell.extensions.blur-my-shell.lockscreen blur 2>/dev/null || echo '?')"
echo "  lockscreen.pipeline       = $(gs get org.gnome.shell.extensions.blur-my-shell.lockscreen pipeline 2>/dev/null || echo '?')"
echo "  power-saver               = $(gs get org.gnome.shell.extensions.blur-my-shell power-saver 2>/dev/null || echo '?')"
echo "  panel.blur                = $(gs get org.gnome.shell.extensions.blur-my-shell.panel blur 2>/dev/null || echo '?')"
echo "  panel.pipeline            = $(gs get org.gnome.shell.extensions.blur-my-shell.panel pipeline 2>/dev/null || echo '?')"
echo "  panel.style-panel         = $(gs get org.gnome.shell.extensions.blur-my-shell.panel style-panel 2>/dev/null || echo '?')"
echo "  dash-to-dock.blur         = $(gs get org.gnome.shell.extensions.blur-my-shell.dash-to-dock blur 2>/dev/null || echo '?')"
echo "  applications.blur         = $(gs get org.gnome.shell.extensions.blur-my-shell.applications blur 2>/dev/null || echo '?')"
echo "  applications.whitelist    = $(gs get org.gnome.shell.extensions.blur-my-shell.applications whitelist 2>/dev/null || echo '?')"
echo "  applications.opacity      = $(gs get org.gnome.shell.extensions.blur-my-shell.applications opacity 2>/dev/null || echo '?')"
echo "  applications.dynamic-opacity = $(gs get org.gnome.shell.extensions.blur-my-shell.applications dynamic-opacity 2>/dev/null || echo '?')"
echo "  applications.blur-menus   = $(gs get org.gnome.shell.extensions.blur-my-shell.applications blur-menus 2>/dev/null || echo '?')"
echo "  applications.pipeline     = $(gs get org.gnome.shell.extensions.blur-my-shell.applications pipeline 2>/dev/null || echo '?')"
echo "  popup.blur                = $(gs get org.gnome.shell.extensions.blur-my-shell.popup blur 2>/dev/null || echo '?')"
echo "  popup.blur-quick-settings = $(gs get org.gnome.shell.extensions.blur-my-shell.popup blur-quick-settings 2>/dev/null || echo '?')"
echo "  popup.pipeline            = $(gs get org.gnome.shell.extensions.blur-my-shell.popup pipeline 2>/dev/null || echo '?')"
echo "  popup.style-popup         = $(gs get org.gnome.shell.extensions.blur-my-shell.popup style-popup 2>/dev/null || echo '?')"
echo "  soft-dialog-dim extension = $DIALOG_EXT_UUID (enabled; loads at next login if new)"
echo
echo "Done. On Wayland, log out and back in for the theme change to take effect."
echo "The soft-dialog-dim extension also needs one login to start if it was just installed."
echo "Lock-screen blur needs no logout: lock once with Super+L and it is there."
