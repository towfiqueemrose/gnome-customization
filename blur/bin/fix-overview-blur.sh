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

# Override for another theme/location: THEME_DIR=... ./fix-overview-blur.sh
THEME_DIR="${THEME_DIR:-$HOME/.themes/Nebula-Glass/gnome-shell}"
CSS="$THEME_DIR/gnome-shell.css"
UUID="blur-my-shell@aunetx"
ORIGINAL_BG="#222226"

# App windows that get the translucent + blurred-wallpaper look.
APPS_WHITELIST="['org.gnome.Nautilus', 'org.gnome.Settings', 'gnome-control-center', 'org.gnome.Ptyxis', 'kitty']"
# 255 = fully opaque, lower = more transparent (text gets fainter).
APPS_OPACITY=200
# Dedicated app-only pipeline so a softer blur here does not change the
# overview/lock-screen/pop-up blur. Radius is the dual-kawase blur radius.
APPS_PIPELINE_ID="pipeline_apps_soft"
APPS_PIPELINE_NAME="Soft (apps)"
APPS_BLUR_RADIUS=18

# Marker block appended to Blur My Shell's stylesheet to make Quick Settings
# tile labels/icons blue (#87b9fb) on dark translucent pills, overriding
# BMS's style-popup=0 dark text. Disabled tiles use the same deep navy fill
# as enabled tiles (with dimmed text and a subtle border) and deepen further
# on hover, so the wallpaper never washes them out.
QS_TEXT_COLOR="${QS_TEXT_COLOR:-#87b9fb}"
QS_ACTIVE_BG="${QS_ACTIVE_BG:-#14263E}"
QS_INACTIVE_BG="${QS_INACTIVE_BG:-#14263E}"
QS_INACTIVE_HOVER_BG="${QS_INACTIVE_HOVER_BG:-#102035}"
QS_INACTIVE_ACTIVE_BG="${QS_INACTIVE_ACTIVE_BG:-#0C1A2C}"
QS_INACTIVE_FG="${QS_INACTIVE_FG:-rgba(135, 185, 251, 0.62)}"
# Lock-screen backdrop: deep navy tinted over the blurred wallpaper so the
# light-blue clock, entry text and buttons stay legible.
LOCK_BG_COLOR="${LOCK_BG_COLOR:-rgba(18, 28, 46, 0.9)}"
QS_CSS_BEGIN="/* >>> nebula-quick-settings-white >>> */"
QS_CSS_END="/* <<< nebula-quick-settings-white <<< */"

# Shell pop-ups (Quick Settings, calendar, notifications, menus...) get a
# brighter, clearer glass: softer blur, lifted brightness, a little saturation
# and a hint of grain to avoid banding. POPUP_STYLE=0 selects the light
# translucent controls in Blur My Shell 80+; the marker block above then keeps
# tile labels/icons blue on dark translucent pills.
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

backup_css() {
    cp -a "$CSS" "$CSS.bak-$(date +%Y%m%d-%H%M%S)"
}

# Reload the running shell's theme so custom extension stylesheets are
# re-read from disk (needed on Wayland, where CSS edits are otherwise picked up
# only at login). Toggling the User Themes setting calls Main.loadTheme().
reload_shell_theme() {
    local theme
    theme=$(gsettings get org.gnome.shell.extensions.user-theme name 2>/dev/null || true)
    if [ -n "$theme" ] && [ "$theme" != "''" ]; then
        gsettings set org.gnome.shell.extensions.user-theme name ''
        sleep 0.3
        gsettings set org.gnome.shell.extensions.user-theme name "$theme"
        sleep 0.5
    fi
}

# Add/remove our purple Quick Settings rules at the end of Blur My Shell's
# stylesheet (idempotent, marker-delimited, with a timestamped backup).
qs_text_css() { # apply | remove
    local action="${1:-apply}" css="$EXT_DIR/stylesheet.css" tmp
    if [ -z "$EXT_DIR" ] || [ ! -f "$css" ]; then
        echo "WARNING: Blur My Shell stylesheet not found; skipping Quick Settings text override." >&2
        return 0
    fi
    tmp=$(mktemp)
    awk -v b="$QS_CSS_BEGIN" -v e="$QS_CSS_END" '
        $0 == b { skip = 1; next }
        $0 == e { skip = 0; next }
        !skip { print }
    ' "$css" | sed -e :a -e '/^\n*$/{$d;N;ba' -e '}' > "$tmp"
    if [ "$action" = "apply" ]; then
        # Calendar "today" gets an accent-filled circle in both the base theme
        # and Blur My Shell's light/dark popup styles, with separate rules for
        # hover/focus/active/selected/checked states. Generate the full set so
        # none of those states falls back to the old purple/pink accent.
        local today_states=(
            "" ":hover" ":focus" ":focus:hover" ":active" ":active:hover"
            ":active:focus" ":selected" ":selected:hover" ":selected:focus"
            ":checked" ":checked:hover" ":checked:active" ":checked:focus"
            ":insensitive"
        )
        local pfx state today_selectors=""
        for pfx in "" ".bms-popup-background-light " ".bms-popup-background-dark " \
                   ".bms-popup-surface-light " ".bms-popup-surface-dark "; do
            for state in "${today_states[@]}"; do
                today_selectors+="${pfx}.calendar .calendar-day.calendar-today${state},"$'\n'
            done
        done
        TODAY_SELECTORS="${today_selectors%,$'\n'}"
        TODAY_SELECTORS="${TODAY_SELECTORS%,}"

        # Lock-screen / login-dialog buttons and list items. The doubled
        # .unlock-dialog / .login-dialog class raises specificity above the
        # Nebula-Glass lock-screen override, which is loaded afterwards in
        # unlock-dialog mode via nebula-lock-theme's unlock-dialog.css symlink.
        local lock_button_selectors=(
            ".unlock-dialog.unlock-dialog .login-button"
            ".unlock-dialog.unlock-dialog .web-login-prompt-button"
            ".login-dialog.login-dialog .login-button"
            ".login-dialog.login-dialog .web-login-prompt-button"
            ".unlock-dialog.unlock-dialog .button"
            ".unlock-dialog.unlock-dialog .icon-button"
            ".unlock-dialog.unlock-dialog .login-dialog-button.next-button"
            ".unlock-dialog.unlock-dialog .login-dialog-button.a11y-button"
            ".unlock-dialog.unlock-dialog .login-dialog-button.cancel-button"
            ".unlock-dialog.unlock-dialog .login-dialog-button.switch-user-button"
            ".unlock-dialog.unlock-dialog .login-dialog-button.login-dialog-auth-menu-button"
            ".unlock-dialog.unlock-dialog .login-dialog-button.login-dialog-session-list-button"
            ".unlock-dialog.unlock-dialog .login-dialog-button"
            ".login-dialog.login-dialog .login-dialog-button.next-button"
            ".login-dialog.login-dialog .login-dialog-button.a11y-button"
            ".login-dialog.login-dialog .login-dialog-button.cancel-button"
            ".login-dialog.login-dialog .login-dialog-button.switch-user-button"
            ".login-dialog.login-dialog .login-dialog-button.login-dialog-auth-menu-button"
            ".login-dialog.login-dialog .login-dialog-button.login-dialog-session-list-button"
            ".login-dialog.login-dialog .login-dialog-button"
            ".unlock-dialog.unlock-dialog .login-dialog-auth-list-item"
            ".unlock-dialog.unlock-dialog .login-dialog-auth-list-title"
            ".login-dialog.login-dialog .login-dialog-auth-list-item"
            ".login-dialog.login-dialog .login-dialog-auth-list-title"
            ".login-dialog-not-listed-button"
            ".unlock-dialog-notifications-container .message StButton"
            ".unlock-dialog-notifications-container .unlock-dialog-notification-source StButton"
            ".unlock-dialog-notification-count-text"
            ".unlock-dialog .message .message-header .message-expand-button"
            ".unlock-dialog .message .message-header .message-close-button"
            ".unlock-dialog .message-notification-group .message-collapse-button"
            ".unlock-dialog .calendar .calendar-month-header .pager-button"
        )
        local sel out
        lock_sel() {
            local suffix="$1" item
            out=""
            for item in "${lock_button_selectors[@]}"; do
                out+="${item}${suffix},"$'\n'
            done
            out="${out%,$'\n'}"
            printf '%s' "${out%,}"
        }
        LOCK_BUTTONS="$(lock_sel '')"
        LOCK_BUTTONS_HOVER="$(lock_sel ':hover')"
        LOCK_BUTTONS_FOCUS="$(lock_sel ':focus')"
        LOCK_BUTTONS_SELECTED="$(lock_sel ':selected')"
        LOCK_BUTTONS_CHECKED="$(lock_sel ':checked')"
        LOCK_BUTTONS_ACTIVE="$(lock_sel ':active')"
        LOCK_BUTTONS_INSENSITIVE="$(lock_sel ':insensitive')"
        cat >> "$tmp" <<CSS

/* >>> nebula-quick-settings-white >>> */
/* Blur My Shell style-popup=0 ("light translucent controls") sets dark text
   on Quick Settings tiles, which is illegible over the dark glass popup.
   Disabled tiles get the deep ${QS_INACTIVE_BG} fill with dimmed
   ${QS_INACTIVE_FG} text and a subtle border (deepening to
   ${QS_INACTIVE_HOVER_BG} on hover); enabled (:checked) tiles get the same
   ${QS_ACTIVE_BG} fill with a bright blue border and full ${QS_TEXT_COLOR}
   text. */
.bms-popup-background-light .quick-settings .quick-toggle,
.bms-popup-background-light .quick-settings .quick-toggle-has-menu .quick-toggle-menu-button {
    color: ${QS_INACTIVE_FG} !important;
    background-color: ${QS_INACTIVE_BG} !important;
    border: 1px solid rgba(135, 185, 251, 0.28) !important;
    box-shadow: none !important;
}
/* Wi-Fi and other Quick Settings status icons use the same blue as labels;
   force symbolic styling so the icon theme's built-in white/grey colour does
   not override the actor's foreground colour. */
.bms-popup-background-light .quick-settings .quick-toggle-icon,
.bms-popup-background-light .quick-settings .quick-toggle StIcon,
.bms-popup-background-light .quick-settings .icon-button StIcon,
.bms-popup-background-light .quick-settings-system-item StIcon {
    color: ${QS_TEXT_COLOR} !important;
    -st-icon-style: symbolic !important;
}
/* Action buttons (power off/lock/screenshot/settings, slider icons/menu
   arrows, battery pill) are always actionable, so use the same solid navy
   fill as enabled tiles for a consistent, readable look. */
.bms-popup-background-light .quick-settings .icon-button,
.bms-popup-background-light .quick-settings-system-item .button,
.bms-popup-background-light .quick-settings-system-item .icon-button,
.bms-popup-background-light .quick-settings-system-item .power-item,
.bms-popup-background-light .quick-slider .icon-button,
.bms-popup-background-light .quick-slider .message-expand-button,
.bms-popup-background-light .quick-slider .message-close-button {
    color: ${QS_TEXT_COLOR} !important;
    background-color: ${QS_ACTIVE_BG} !important;
    border: 1px solid rgba(135, 185, 251, 0.45) !important;
}
.bms-popup-background-light .quick-settings .quick-toggle:hover,
.bms-popup-background-light .quick-settings .quick-toggle:focus,
.bms-popup-background-light .quick-settings .quick-toggle-has-menu .quick-toggle-menu-button:hover,
.bms-popup-background-light .quick-settings .quick-toggle-has-menu .quick-toggle-menu-button:focus {
    color: ${QS_TEXT_COLOR} !important;
    background-color: ${QS_INACTIVE_HOVER_BG} !important;
    border-color: rgba(135, 185, 251, 0.6) !important;
}
.bms-popup-background-light .quick-settings .quick-toggle:focus,
.bms-popup-background-light .quick-settings .quick-toggle-has-menu .quick-toggle-menu-button:focus {
    box-shadow: inset 0 0 0 2px rgba(135, 185, 251, 0.55) !important;
}
.bms-popup-background-light .quick-settings .icon-button:hover,
.bms-popup-background-light .quick-settings .icon-button:focus,
.bms-popup-background-light .quick-settings-system-item .button:hover,
.bms-popup-background-light .quick-settings-system-item .button:focus,
.bms-popup-background-light .quick-settings-system-item .icon-button:hover,
.bms-popup-background-light .quick-settings-system-item .icon-button:focus,
.bms-popup-background-light .quick-settings-system-item .power-item:hover,
.bms-popup-background-light .quick-settings-system-item .power-item:focus,
.bms-popup-background-light .quick-slider .icon-button:hover,
.bms-popup-background-light .quick-slider .icon-button:focus {
    color: ${QS_TEXT_COLOR} !important;
    background-color: st-lighten(${QS_ACTIVE_BG}, 8%) !important;
    border-color: rgba(135, 185, 251, 0.65) !important;
}
.bms-popup-background-light .quick-settings .icon-button:focus,
.bms-popup-background-light .quick-settings-system-item .button:focus,
.bms-popup-background-light .quick-settings-system-item .icon-button:focus,
.bms-popup-background-light .quick-settings-system-item .power-item:focus,
.bms-popup-background-light .quick-slider .icon-button:focus {
    box-shadow: inset 0 0 0 2px rgba(135, 185, 251, 0.55) !important;
}
.bms-popup-background-light .quick-settings .quick-toggle:active,
.bms-popup-background-light .quick-settings .quick-toggle-has-menu .quick-toggle-menu-button:active {
    background-color: ${QS_INACTIVE_ACTIVE_BG} !important;
    border-color: rgba(135, 185, 251, 0.5) !important;
}
.bms-popup-background-light .quick-settings .icon-button:active,
.bms-popup-background-light .quick-settings-system-item .button:active,
.bms-popup-background-light .quick-settings-system-item .icon-button:active,
.bms-popup-background-light .quick-settings-system-item .power-item:active,
.bms-popup-background-light .quick-slider .icon-button:active {
    color: ${QS_TEXT_COLOR} !important;
    background-color: st-darken(${QS_ACTIVE_BG}, 4%) !important;
    border-color: rgba(135, 185, 251, 0.55) !important;
}
.bms-popup-background-light .quick-settings .quick-toggle:checked,
.bms-popup-background-light .quick-settings .quick-toggle-has-menu .quick-toggle-menu-button:checked {
    color: ${QS_TEXT_COLOR} !important;
    background-color: ${QS_ACTIVE_BG} !important;
    border: 1px solid rgba(135, 185, 251, 0.65) !important;
    box-shadow: none !important;
}
.bms-popup-background-light .quick-settings .quick-toggle:checked:hover,
.bms-popup-background-light .quick-settings .quick-toggle:hover:checked,
.bms-popup-background-light .quick-settings .quick-toggle-has-menu .quick-toggle-menu-button:checked:hover {
    color: ${QS_TEXT_COLOR} !important;
    background-color: st-darken(${QS_ACTIVE_BG}, 4%) !important;
    border-color: rgba(135, 185, 251, 0.75) !important;
}
.bms-popup-background-light .quick-settings .quick-toggle:checked:active,
.bms-popup-background-light .quick-settings .quick-toggle:active:checked,
.bms-popup-background-light .quick-settings .quick-toggle-has-menu .quick-toggle-menu-button:checked:active {
    color: ${QS_TEXT_COLOR} !important;
    background-color: st-darken(${QS_ACTIVE_BG}, 9%) !important;
    border-color: rgba(135, 185, 251, 0.8) !important;
}

/* Notification cards: style-popup=0 makes them white-translucent, which hides
   the light-blue text. Give every notification a dark translucent navy card
   with a soft blue edge so it stands out over the glass popup and wallpaper. */
.message,
.notification-banner,
.bms-popup-background-light .message,
.bms-popup-surface-light .message,
.bms-popup-background-dark .message,
.bms-popup-surface-dark .message,
.bms-popup-background-light .message-list .message,
.bms-popup-surface-light .message-list .message,
.bms-popup-background-dark .message-list .message,
.bms-popup-surface-dark .message-list .message {
    background-color: rgba(18, 28, 46, 0.86) !important;
    border: 1px solid rgba(135, 185, 251, 0.28);
    box-shadow: 0 2px 8px rgba(0, 0, 0, 0.35);
    color: ${QS_TEXT_COLOR} !important;
}
.message:second-in-stack,
.bms-popup-background-light .message:second-in-stack,
.bms-popup-surface-light .message:second-in-stack,
.bms-popup-background-dark .message:second-in-stack,
.bms-popup-surface-dark .message:second-in-stack {
    background-color: rgba(22, 34, 54, 0.82) !important;
}
.message:lower-in-stack,
.bms-popup-background-light .message:lower-in-stack,
.bms-popup-surface-light .message:lower-in-stack,
.bms-popup-background-dark .message:lower-in-stack,
.bms-popup-surface-dark .message:lower-in-stack {
    background-color: rgba(14, 22, 38, 0.78) !important;
}
.message-list .message:hover,
.message-list .message:focus,
.message-list .message:active,
.bms-popup-background-light .message-list .message:hover,
.bms-popup-surface-light .message-list .message:hover,
.bms-popup-background-dark .message-list .message:hover,
.bms-popup-surface-dark .message-list .message:hover,
.bms-popup-background-light .message-list .message:focus,
.bms-popup-surface-light .message-list .message:focus,
.bms-popup-background-dark .message-list .message:focus,
.bms-popup-surface-dark .message-list .message:focus,
.bms-popup-background-light .message-list .message:active,
.bms-popup-surface-light .message-list .message:active,
.bms-popup-background-dark .message-list .message:active,
.bms-popup-surface-dark .message-list .message:active {
    background-color: rgba(30, 46, 72, 0.9) !important;
}
.message-header,
.message-header .message-header-content .event-time,
.message-header .message-header-content .message-source-title,
.message-header .message-source-icon,
.message-box .message-content .message-title,
.message-box .message-content .message-body {
    color: ${QS_TEXT_COLOR} !important;
}

/* Events / weather / world-clocks cards under the calendar month grid:
   style-popup=0 gives them white-translucent backgrounds that wash out the
   light-blue text. Match the dark navy notification cards instead. */
.events-button,
.world-clocks-button,
.weather-button,
.bms-popup-background-light .events-button,
.bms-popup-background-light .world-clocks-button,
.bms-popup-background-light .weather-button,
.bms-popup-surface-light .events-button,
.bms-popup-surface-light .world-clocks-button,
.bms-popup-surface-light .weather-button,
.bms-popup-background-dark .events-button,
.bms-popup-background-dark .world-clocks-button,
.bms-popup-background-dark .weather-button,
.bms-popup-surface-dark .events-button,
.bms-popup-surface-dark .world-clocks-button,
.bms-popup-surface-dark .weather-button {
    background-color: rgba(18, 28, 46, 0.86) !important;
    border: 1px solid rgba(135, 185, 251, 0.28);
    box-shadow: 0 2px 8px rgba(0, 0, 0, 0.35);
    color: ${QS_TEXT_COLOR} !important;
}
.events-button:hover,
.world-clocks-button:hover,
.weather-button:hover,
.bms-popup-background-light .events-button:hover,
.bms-popup-background-light .world-clocks-button:hover,
.bms-popup-background-light .weather-button:hover,
.bms-popup-surface-light .events-button:hover,
.bms-popup-background-dark .events-button:hover,
.bms-popup-background-dark .world-clocks-button:hover,
.bms-popup-background-dark .weather-button:hover {
    background-color: rgba(30, 46, 72, 0.9) !important;
}
.events-button:active,
.events-button:focus,
.world-clocks-button:active,
.world-clocks-button:focus,
.weather-button:active,
.weather-button:focus,
.bms-popup-background-light .events-button:active,
.bms-popup-background-light .events-button:focus,
.bms-popup-background-light .world-clocks-button:active,
.bms-popup-background-light .world-clocks-button:focus,
.bms-popup-background-light .weather-button:active,
.bms-popup-background-light .weather-button:focus,
.bms-popup-background-dark .events-button:active,
.bms-popup-background-dark .events-button:focus,
.bms-popup-background-dark .world-clocks-button:active,
.bms-popup-background-dark .world-clocks-button:focus,
.bms-popup-background-dark .weather-button:active,
.bms-popup-background-dark .weather-button:focus {
    background-color: rgba(36, 54, 84, 0.92) !important;
}
.events-button .events-box .events-list .event-box {
    background-color: rgba(30, 46, 72, 0.6);
    border-radius: 8px;
    padding: 4px 6px;
}
.events-button StLabel,
.events-button .events-box .events-title,
.events-button .events-box .events-list .event-box .event-summary,
.events-button .events-box .events-list .event-box .event-time,
.events-button .events-box .events-list .event-placeholder,
.world-clocks-button StLabel,
.world-clocks-button .world-clocks-header,
.world-clocks-button .world-clocks-grid .world-clocks-timezone,
.world-clocks-button .world-clocks-grid .world-clocks-time,
.weather-button StLabel,
.weather-button .weather-box .weather-header-box .weather-header,
.weather-button .weather-box .weather-grid .weather-forecast-time,
.weather-button .weather-box .weather-grid .weather-forecast-temp {
    color: ${QS_TEXT_COLOR} !important;
}

/* Power Off / Quick Settings submenus (Power Off, Wi-Fi, Bluetooth, ...):
   BMS style-popup=0 makes these bright translucent white, so the light-blue
   items wash out. Match the enabled tile look instead: solid navy fill, a
   blue edge and full ${QS_TEXT_COLOR} labels/hover states. */
.bms-popup-background-light .quick-toggle-menu,
.bms-popup-surface-light .quick-toggle-menu,
.bms-popup-background-light .quick-toggle-menu.bms-popup-blurred,
.bms-popup-surface-light .quick-toggle-menu.bms-popup-blurred {
    background-color: ${QS_ACTIVE_BG} !important;
    border: 1px solid rgba(135, 185, 251, 0.55) !important;
    box-shadow: 0 2px 8px rgba(0, 0, 0, 0.35) !important;
    color: ${QS_TEXT_COLOR} !important;
}
.bms-popup-background-light .quick-toggle-menu .header .title,
.bms-popup-background-light .quick-toggle-menu .header .subtitle,
.bms-popup-background-light .quick-toggle-menu .popup-menu-item,
.bms-popup-background-light .quick-toggle-menu .popup-menu-item StLabel,
.bms-popup-surface-light .quick-toggle-menu .header .title,
.bms-popup-surface-light .quick-toggle-menu .header .subtitle,
.bms-popup-surface-light .quick-toggle-menu .popup-menu-item,
.bms-popup-surface-light .quick-toggle-menu .popup-menu-item StLabel {
    color: ${QS_TEXT_COLOR} !important;
}
.bms-popup-background-light .quick-toggle-menu .header .icon,
.bms-popup-surface-light .quick-toggle-menu .header .icon {
    background-color: rgba(135, 185, 251, 0.16) !important;
    color: ${QS_TEXT_COLOR} !important;
}
.bms-popup-background-light .quick-toggle-menu .popup-menu-item:hover,
.bms-popup-background-light .quick-toggle-menu .popup-menu-item:focus,
.bms-popup-background-light .quick-toggle-menu .popup-menu-item:selected,
.bms-popup-surface-light .quick-toggle-menu .popup-menu-item:hover,
.bms-popup-surface-light .quick-toggle-menu .popup-menu-item:focus,
.bms-popup-surface-light .quick-toggle-menu .popup-menu-item:selected {
    background-color: rgba(38, 58, 88, 0.95) !important;
    color: ${QS_TEXT_COLOR} !important;
}
.bms-popup-background-light .quick-toggle-menu .popup-menu-item:active,
.bms-popup-surface-light .quick-toggle-menu .popup-menu-item:active {
    background-color: rgba(48, 74, 112, 0.95) !important;
    color: ${QS_TEXT_COLOR} !important;
}
.bms-popup-background-light .quick-toggle-menu .popup-menu-item:insensitive,
.bms-popup-surface-light .quick-toggle-menu .popup-menu-item:insensitive {
    color: ${QS_INACTIVE_FG} !important;
    background-color: transparent !important;
}
.bms-popup-background-light .quick-toggle-menu .popup-separator-menu-item,
.bms-popup-surface-light .quick-toggle-menu .popup-separator-menu-item {
    background-color: transparent !important;
}
.bms-popup-background-light .quick-toggle-menu .popup-separator-menu-item .popup-separator-menu-item-separator,
.bms-popup-surface-light .quick-toggle-menu .popup-separator-menu-item .popup-separator-menu-item-separator {
    background-color: rgba(135, 185, 251, 0.28) !important;
}

/* Top-bar popups (clipboard indicator, language/input-source switch, status
   menus): match the Power Off submenu's solid navy fill, blue edge and
   ${QS_TEXT_COLOR} labels/hover states. */
.bms-popup-background-light .popup-menu-content,
.bms-popup-background-light .popup-menu-content.bms-popup-blurred,
.bms-popup-background-light .popup-menu-content.bms-popup-blur-parent,
.bms-popup-background-light .popup-sub-menu,
.bms-popup-background-dark .popup-menu-content,
.bms-popup-background-dark .popup-menu-content.bms-popup-blurred,
.bms-popup-background-dark .popup-menu-content.bms-popup-blur-parent,
.bms-popup-background-dark .popup-sub-menu,
.bms-popup-surface-light .popup-menu-content,
.bms-popup-surface-light .popup-menu-content.bms-popup-blurred,
.bms-popup-surface-light .popup-menu-content.bms-popup-blur-parent,
.bms-popup-surface-light .popup-sub-menu,
.bms-popup-surface-dark .popup-menu-content,
.bms-popup-surface-dark .popup-menu-content.bms-popup-blurred,
.bms-popup-surface-dark .popup-menu-content.bms-popup-blur-parent,
.bms-popup-surface-dark .popup-sub-menu {
    background-color: ${QS_ACTIVE_BG} !important;
    border: 1px solid rgba(135, 185, 251, 0.55) !important;
    box-shadow: 0 2px 8px rgba(0, 0, 0, 0.35) !important;
    color: ${QS_TEXT_COLOR} !important;
}
.bms-popup-background-light .popup-menu-content .popup-menu-item,
.bms-popup-background-light .popup-menu-content .popup-menu-item StLabel,
.bms-popup-background-light .popup-menu-content .popup-menu-section,
.bms-popup-background-light .popup-menu-content .clipboard-indicator-empty-state,
.bms-popup-background-light .popup-menu-content .clipboard-indicator-empty-state StLabel,
.bms-popup-background-dark .popup-menu-content .popup-menu-item,
.bms-popup-background-dark .popup-menu-content .popup-menu-item StLabel,
.bms-popup-background-dark .popup-menu-content .popup-menu-section,
.bms-popup-background-dark .popup-menu-content .clipboard-indicator-empty-state,
.bms-popup-background-dark .popup-menu-content .clipboard-indicator-empty-state StLabel,
.bms-popup-surface-light .popup-menu-content .popup-menu-item,
.bms-popup-surface-light .popup-menu-content .popup-menu-item StLabel,
.bms-popup-surface-light .popup-menu-content .popup-menu-section,
.bms-popup-surface-dark .popup-menu-content .popup-menu-item,
.bms-popup-surface-dark .popup-menu-content .popup-menu-item StLabel,
.bms-popup-surface-dark .popup-menu-content .popup-menu-section {
    color: ${QS_TEXT_COLOR} !important;
}
.bms-popup-background-light .popup-menu-content .popup-menu-item:hover,
.bms-popup-background-light .popup-menu-content .popup-menu-item:focus,
.bms-popup-background-light .popup-menu-content .popup-menu-item:selected,
.bms-popup-background-light .popup-menu-content .popup-menu-item:checked,
.bms-popup-background-dark .popup-menu-content .popup-menu-item:hover,
.bms-popup-background-dark .popup-menu-content .popup-menu-item:focus,
.bms-popup-background-dark .popup-menu-content .popup-menu-item:selected,
.bms-popup-background-dark .popup-menu-content .popup-menu-item:checked,
.bms-popup-surface-light .popup-menu-content .popup-menu-item:hover,
.bms-popup-surface-light .popup-menu-content .popup-menu-item:focus,
.bms-popup-surface-light .popup-menu-content .popup-menu-item:selected,
.bms-popup-surface-light .popup-menu-content .popup-menu-item:checked,
.bms-popup-surface-dark .popup-menu-content .popup-menu-item:hover,
.bms-popup-surface-dark .popup-menu-content .popup-menu-item:focus,
.bms-popup-surface-dark .popup-menu-content .popup-menu-item:selected,
.bms-popup-surface-dark .popup-menu-content .popup-menu-item:checked {
    background-color: rgba(38, 58, 88, 0.95) !important;
    color: ${QS_TEXT_COLOR} !important;
}
.bms-popup-background-light .popup-menu-content .popup-menu-item:active,
.bms-popup-background-dark .popup-menu-content .popup-menu-item:active,
.bms-popup-surface-light .popup-menu-content .popup-menu-item:active,
.bms-popup-surface-dark .popup-menu-content .popup-menu-item:active {
    background-color: rgba(48, 74, 112, 0.95) !important;
    color: ${QS_TEXT_COLOR} !important;
}
.bms-popup-background-light .popup-menu-content .popup-menu-item:insensitive,
.bms-popup-background-dark .popup-menu-content .popup-menu-item:insensitive,
.bms-popup-surface-light .popup-menu-content .popup-menu-item:insensitive,
.bms-popup-surface-dark .popup-menu-content .popup-menu-item:insensitive {
    color: ${QS_INACTIVE_FG} !important;
    background-color: transparent !important;
}
.bms-popup-background-light .popup-menu-content StEntry,
.bms-popup-background-dark .popup-menu-content StEntry,
.bms-popup-surface-light .popup-menu-content StEntry,
.bms-popup-surface-dark .popup-menu-content StEntry {
    color: ${QS_TEXT_COLOR} !important;
    background-color: rgba(14, 26, 44, 0.65) !important;
    border-color: rgba(135, 185, 251, 0.35) !important;
}
.bms-popup-background-light .popup-menu-content .popup-separator-menu-item,
.bms-popup-background-dark .popup-menu-content .popup-separator-menu-item,
.bms-popup-surface-light .popup-menu-content .popup-separator-menu-item,
.bms-popup-surface-dark .popup-menu-content .popup-separator-menu-item {
    background-color: transparent !important;
}
.bms-popup-background-light .popup-menu-content .popup-separator-menu-item .popup-separator-menu-item-separator,
.bms-popup-background-dark .popup-menu-content .popup-separator-menu-item .popup-separator-menu-item-separator,
.bms-popup-surface-light .popup-menu-content .popup-separator-menu-item .popup-separator-menu-item-separator,
.bms-popup-surface-dark .popup-menu-content .popup-separator-menu-item .popup-separator-menu-item-separator {
    background-color: rgba(135, 185, 251, 0.28) !important;
}

/* Power Off / Restart / Log Out confirmation dialogs: give the modal the same
   solid ${QS_ACTIVE_BG} fill, blue border and ${QS_TEXT_COLOR} labels/buttons
   as the Power Off submenu. Semantic battery warnings keep their amber hue. */
.modal-dialog,
.modal-dialog.end-session-dialog,
.bms-popup-background-light .modal-dialog,
.bms-popup-background-dark .modal-dialog,
.bms-popup-surface-light .modal-dialog,
.bms-popup-surface-dark .modal-dialog {
    background-color: ${QS_ACTIVE_BG} !important;
    border: 1px solid rgba(135, 185, 251, 0.55) !important;
    box-shadow: 0 2px 8px rgba(0, 0, 0, 0.35) !important;
    color: ${QS_TEXT_COLOR} !important;
}
.modal-dialog .message-dialog-title,
.modal-dialog .message-dialog-description,
.modal-dialog .dialog-list-title,
.modal-dialog .dialog-list .dialog-list-box .dialog-list-item .dialog-list-item-title,
.modal-dialog .dialog-list .dialog-list-box .dialog-list-item .dialog-list-item-description,
.modal-dialog .dialog-list .dialog-list-box .dialog-list-item .dialog-list-item-title-description,
.end-session-dialog .dialog-list-title,
.bms-popup-background-light .modal-dialog .message-dialog-title,
.bms-popup-background-light .modal-dialog .message-dialog-description,
.bms-popup-background-light .end-session-dialog .dialog-list-title,
.bms-popup-background-dark .modal-dialog .message-dialog-title,
.bms-popup-background-dark .modal-dialog .message-dialog-description,
.bms-popup-background-dark .end-session-dialog .dialog-list-title,
.bms-popup-surface-light .modal-dialog .message-dialog-title,
.bms-popup-surface-light .modal-dialog .message-dialog-description,
.bms-popup-surface-light .end-session-dialog .dialog-list-title,
.bms-popup-surface-dark .modal-dialog .message-dialog-title,
.bms-popup-surface-dark .modal-dialog .message-dialog-description,
.bms-popup-surface-dark .end-session-dialog .dialog-list-title {
    color: ${QS_TEXT_COLOR} !important;
}
.end-session-dialog .dialog-list-title,
.bms-popup-background-light .end-session-dialog .dialog-list-title,
.bms-popup-background-dark .end-session-dialog .dialog-list-title,
.bms-popup-surface-light .end-session-dialog .dialog-list-title,
.bms-popup-surface-dark .end-session-dialog .dialog-list-title {
    background-color: rgba(135, 185, 251, 0.08) !important;
}
.modal-dialog .modal-dialog-button-box .modal-dialog-button,
.bms-popup-background-light .modal-dialog .button,
.bms-popup-background-light .modal-dialog .modal-dialog-button-box .modal-dialog-button,
.bms-popup-background-dark .modal-dialog .button,
.bms-popup-background-dark .modal-dialog .modal-dialog-button-box .modal-dialog-button,
.bms-popup-surface-light .modal-dialog .button,
.bms-popup-surface-light .modal-dialog .modal-dialog-button-box .modal-dialog-button,
.bms-popup-surface-dark .modal-dialog .button,
.bms-popup-surface-dark .modal-dialog .modal-dialog-button-box .modal-dialog-button {
    color: ${QS_TEXT_COLOR} !important;
    background-color: ${QS_ACTIVE_BG} !important;
    border: 1px solid rgba(135, 185, 251, 0.35) !important;
    box-shadow: none !important;
}
.modal-dialog .modal-dialog-button-box .modal-dialog-button:hover,
.modal-dialog .modal-dialog-button-box .modal-dialog-button:focus,
.modal-dialog .modal-dialog-button-box .modal-dialog-button:selected,
.modal-dialog .modal-dialog-button-box .modal-dialog-button:checked,
.bms-popup-background-light .modal-dialog .button:hover,
.bms-popup-background-light .modal-dialog .button:focus,
.bms-popup-background-light .modal-dialog .modal-dialog-button-box .modal-dialog-button:hover,
.bms-popup-background-light .modal-dialog .modal-dialog-button-box .modal-dialog-button:focus,
.bms-popup-background-dark .modal-dialog .button:hover,
.bms-popup-background-dark .modal-dialog .button:focus,
.bms-popup-background-dark .modal-dialog .modal-dialog-button-box .modal-dialog-button:hover,
.bms-popup-background-dark .modal-dialog .modal-dialog-button-box .modal-dialog-button:focus,
.bms-popup-surface-light .modal-dialog .button:hover,
.bms-popup-surface-light .modal-dialog .button:focus,
.bms-popup-surface-light .modal-dialog .modal-dialog-button-box .modal-dialog-button:hover,
.bms-popup-surface-light .modal-dialog .modal-dialog-button-box .modal-dialog-button:focus,
.bms-popup-surface-dark .modal-dialog .button:hover,
.bms-popup-surface-dark .modal-dialog .button:focus,
.bms-popup-surface-dark .modal-dialog .modal-dialog-button-box .modal-dialog-button:hover,
.bms-popup-surface-dark .modal-dialog .modal-dialog-button-box .modal-dialog-button:focus {
    color: ${QS_TEXT_COLOR} !important;
    background-color: rgba(38, 58, 88, 0.95) !important;
    border-color: rgba(135, 185, 251, 0.55) !important;
    box-shadow: none !important;
}
.modal-dialog .modal-dialog-button-box .modal-dialog-button:focus,
.bms-popup-background-light .modal-dialog .button:focus,
.bms-popup-background-light .modal-dialog .modal-dialog-button-box .modal-dialog-button:focus,
.bms-popup-background-dark .modal-dialog .button:focus,
.bms-popup-background-dark .modal-dialog .modal-dialog-button-box .modal-dialog-button:focus,
.bms-popup-surface-light .modal-dialog .button:focus,
.bms-popup-surface-light .modal-dialog .modal-dialog-button-box .modal-dialog-button:focus,
.bms-popup-surface-dark .modal-dialog .button:focus,
.bms-popup-surface-dark .modal-dialog .modal-dialog-button-box .modal-dialog-button:focus {
    box-shadow: inset 0 0 0 2px rgba(135, 185, 251, 0.55) !important;
}
.modal-dialog .modal-dialog-button-box .modal-dialog-button:active,
.bms-popup-background-light .modal-dialog .button:active,
.bms-popup-background-light .modal-dialog .modal-dialog-button-box .modal-dialog-button:active,
.bms-popup-background-dark .modal-dialog .button:active,
.bms-popup-background-dark .modal-dialog .modal-dialog-button-box .modal-dialog-button:active,
.bms-popup-surface-light .modal-dialog .button:active,
.bms-popup-surface-light .modal-dialog .modal-dialog-button-box .modal-dialog-button:active,
.bms-popup-surface-dark .modal-dialog .button:active,
.bms-popup-surface-dark .modal-dialog .modal-dialog-button-box .modal-dialog-button:active {
    color: ${QS_TEXT_COLOR} !important;
    background-color: rgba(48, 74, 112, 0.95) !important;
    border-color: rgba(135, 185, 251, 0.65) !important;
    box-shadow: none !important;
}
.modal-dialog .modal-dialog-button-box .modal-dialog-button:insensitive,
.bms-popup-background-light .modal-dialog .button:insensitive,
.bms-popup-background-light .modal-dialog .modal-dialog-button-box .modal-dialog-button:insensitive {
    color: ${QS_INACTIVE_FG} !important;
    background-color: ${QS_ACTIVE_BG} !important;
    border-color: rgba(135, 185, 251, 0.10) !important;
}

/* Calendar today: use the ${QS_TEXT_COLOR} text colour as the date circle's
   background, with deep navy digits so the date stays legible. */
${TODAY_SELECTORS} {
    color: ${QS_ACTIVE_BG} !important;
    background-color: ${QS_TEXT_COLOR} !important;
}
.calendar .calendar-day.calendar-today:focus,
.calendar .calendar-day.calendar-today:selected:focus,
.calendar .calendar-day.calendar-today:checked:focus,
.bms-popup-background-light .calendar .calendar-day.calendar-today:focus,
.bms-popup-background-light .calendar .calendar-day.calendar-today:selected:focus,
.bms-popup-background-light .calendar .calendar-day.calendar-today:checked:focus,
.bms-popup-background-dark .calendar .calendar-day.calendar-today:focus,
.bms-popup-background-dark .calendar .calendar-day.calendar-today:selected:focus,
.bms-popup-background-dark .calendar .calendar-day.calendar-today:checked:focus,
.bms-popup-surface-light .calendar .calendar-day.calendar-today:focus,
.bms-popup-surface-light .calendar .calendar-day.calendar-today:selected:focus,
.bms-popup-surface-light .calendar .calendar-day.calendar-today:checked:focus,
.bms-popup-surface-dark .calendar .calendar-day.calendar-today:focus,
.bms-popup-surface-dark .calendar .calendar-day.calendar-today:selected:focus,
.bms-popup-surface-dark .calendar .calendar-day.calendar-today:checked:focus {
    box-shadow: inset 0 0 0 2px rgba(20, 38, 62, 0.45) !important;
}

/* Volume / brightness slider bars: replace the accent (pink/purple) fill with
   the ${QS_TEXT_COLOR} text colour; keep the red overdrive colour intact. */
.slider,
.slider:hover,
.slider:focus,
.bms-popup-background-light .slider,
.bms-popup-background-dark .slider,
.bms-popup-surface-light .slider,
.bms-popup-surface-dark .slider,
.osd-window .level,
.bms-popup-background-light .osd-window .level,
.bms-popup-background-dark .osd-window .level,
.bms-popup-surface-light .osd-window .level,
.bms-popup-surface-dark .osd-window .level {
    color: ${QS_TEXT_COLOR} !important;
    -barlevel-background-color: rgba(135, 185, 251, 0.18) !important;
    -barlevel-active-background-color: ${QS_TEXT_COLOR} !important;
}

/* Lock screen (unlock dialog): apply the same navy/${QS_TEXT_COLOR} pattern
   to the backdrop, clock, avatar, password entry, buttons and notification
   cards. Nebula-Glass's own lock-screen override uses a cyan-violet gradient
   on the login button, cyan focus/caret highlights and white-translucent
   controls, so reset all of those here. */
#lockDialogGroup {
    background-color: ${LOCK_BG_COLOR} !important;
}
#panel.unlock-screen {
    background-color: ${QS_ACTIVE_BG} !important;
    box-shadow: inset 0 -1px 0 rgba(135, 185, 251, 0.28) !important;
}
#panel.unlock-screen .panel-button,
#panel.unlock-screen StLabel {
    color: ${QS_TEXT_COLOR} !important;
    text-shadow: none !important;
}

/* Clock, date and "Click or press a key" hint pill */
.unlock-dialog-clock,
.unlock-dialog-clock .unlock-dialog-clock-time,
.unlock-dialog-clock .unlock-dialog-clock-date,
.unlock-dialog-clock .unlock-dialog-clock-hint {
    color: ${QS_TEXT_COLOR} !important;
    text-shadow: none !important;
}
.unlock-dialog-clock .unlock-dialog-clock-hint {
    background-color: ${QS_ACTIVE_BG} !important;
    border: 1px solid rgba(135, 185, 251, 0.35) !important;
    box-shadow: none !important;
}

/* Avatar and user name */
.unlock-dialog.unlock-dialog .user-widget .user-icon,
.login-dialog.login-dialog .user-widget .user-icon {
    color: ${QS_TEXT_COLOR} !important;
    background-color: ${QS_ACTIVE_BG} !important;
    border: 1px solid rgba(135, 185, 251, 0.55) !important;
    box-shadow: inset 0 0 0 1px rgba(135, 185, 251, 0.10) !important;
}
.unlock-dialog.unlock-dialog .user-widget .user-widget-label,
.login-dialog.login-dialog .user-widget .user-widget-label {
    color: ${QS_TEXT_COLOR} !important;
    text-shadow: none !important;
}

/* Password / prompt entry: solid navy with a blue edge and blue caret */
.unlock-dialog.unlock-dialog .login-dialog-prompt-entry,
.login-dialog.login-dialog .login-dialog-prompt-entry,
.unlock-dialog.unlock-dialog StEntry {
    color: ${QS_TEXT_COLOR} !important;
    background-color: ${QS_ACTIVE_BG} !important;
    border: 1px solid rgba(135, 185, 251, 0.45) !important;
    caret-color: ${QS_TEXT_COLOR} !important;
    selection-background-color: ${QS_TEXT_COLOR} !important;
    selected-color: ${QS_ACTIVE_BG} !important;
    box-shadow: none !important;
    text-shadow: none !important;
}
.unlock-dialog.unlock-dialog .login-dialog-prompt-entry StLabel.hint-text,
.login-dialog.login-dialog .login-dialog-prompt-entry StLabel.hint-text,
.unlock-dialog.unlock-dialog StEntry StLabel.hint-text {
    color: ${QS_INACTIVE_FG} !important;
}
.unlock-dialog.unlock-dialog .login-dialog-prompt-entry:hover,
.login-dialog.login-dialog .login-dialog-prompt-entry:hover,
.unlock-dialog.unlock-dialog StEntry:hover {
    background-color: rgba(38, 58, 88, 0.95) !important;
    border-color: rgba(135, 185, 251, 0.55) !important;
}
.unlock-dialog.unlock-dialog .login-dialog-prompt-entry:focus,
.login-dialog.login-dialog .login-dialog-prompt-entry:focus,
.unlock-dialog.unlock-dialog StEntry:focus {
    background-color: ${QS_ACTIVE_BG} !important;
    border-color: rgba(135, 185, 251, 0.8) !important;
    box-shadow: inset 0 0 0 1px rgba(135, 185, 251, 0.4) !important;
}
.unlock-dialog.unlock-dialog .login-dialog-prompt-entry:insensitive,
.login-dialog.login-dialog .login-dialog-prompt-entry:insensitive {
    color: ${QS_INACTIVE_FG} !important;
    background-color: ${QS_ACTIVE_BG} !important;
    border-color: rgba(135, 185, 251, 0.12) !important;
}

/* Unlock / login / auth / notification buttons: solid ${QS_ACTIVE_BG},
   blue border and ${QS_TEXT_COLOR} label, with no gradient or violet glow. */
${LOCK_BUTTONS} {
    color: ${QS_TEXT_COLOR} !important;
    background-color: ${QS_ACTIVE_BG} !important;
    background-gradient-direction: none !important;
    background-gradient-start: transparent !important;
    background-gradient-end: transparent !important;
    border: 1px solid rgba(135, 185, 251, 0.4) !important;
    box-shadow: none !important;
    text-shadow: none !important;
}
${LOCK_BUTTONS_HOVER},
${LOCK_BUTTONS_FOCUS},
${LOCK_BUTTONS_SELECTED},
${LOCK_BUTTONS_CHECKED} {
    color: ${QS_TEXT_COLOR} !important;
    background-color: rgba(38, 58, 88, 0.95) !important;
    border-color: rgba(135, 185, 251, 0.6) !important;
    box-shadow: none !important;
}
${LOCK_BUTTONS_FOCUS} {
    box-shadow: inset 0 0 0 2px rgba(135, 185, 251, 0.55) !important;
}
${LOCK_BUTTONS_ACTIVE} {
    color: ${QS_TEXT_COLOR} !important;
    background-color: rgba(48, 74, 112, 0.95) !important;
    border-color: rgba(135, 185, 251, 0.7) !important;
    box-shadow: none !important;
}
${LOCK_BUTTONS_INSENSITIVE} {
    color: ${QS_INACTIVE_FG} !important;
    background-color: ${QS_ACTIVE_BG} !important;
    border-color: rgba(135, 185, 251, 0.10) !important;
    box-shadow: none !important;
}

/* Switches and check boxes on the lock screen */
.unlock-dialog .toggle-switch {
    background: rgba(135, 185, 251, 0.18) !important;
    border: 1px solid rgba(135, 185, 251, 0.35) !important;
}
.unlock-dialog .toggle-switch:checked {
    background: ${QS_TEXT_COLOR} !important;
    color: ${QS_ACTIVE_BG} !important;
}
.unlock-dialog .toggle-switch .handle {
    background: ${QS_TEXT_COLOR} !important;
}
.unlock-dialog .toggle-switch:checked .handle {
    background: ${QS_ACTIVE_BG} !important;
}
.unlock-dialog .check-box StIcon {
    border: 2px solid rgba(135, 185, 251, 0.35) !important;
}
.unlock-dialog .check-box:checked StIcon {
    background-color: ${QS_TEXT_COLOR} !important;
    color: ${QS_ACTIVE_BG} !important;
}

/* Lock-screen notification cards: BMS's style-popup=0 makes them white
   translucent; keep the same dark navy cards as the notification popup. */
.unlock-dialog-notifications-container .message,
.unlock-dialog-notifications-container .unlock-dialog-notification-source,
.bms-popup-background-light .unlock-dialog .message,
.bms-popup-background-dark .unlock-dialog .message,
.bms-popup-surface-light .unlock-dialog .message,
.bms-popup-surface-dark .unlock-dialog .message,
.bms-popup-background-light .unlock-dialog .message-list .message,
.bms-popup-background-dark .unlock-dialog .message-list .message,
.bms-popup-surface-light .unlock-dialog .message-list .message,
.bms-popup-surface-dark .unlock-dialog .message-list .message {
    background-color: rgba(18, 28, 46, 0.86) !important;
    border: 1px solid rgba(135, 185, 251, 0.28) !important;
    box-shadow: 0 2px 8px rgba(0, 0, 0, 0.35) !important;
    color: ${QS_TEXT_COLOR} !important;
}
.unlock-dialog-notifications-container .message .message-header,
.unlock-dialog-notifications-container .unlock-dialog-notification-source .message-header {
    color: ${QS_TEXT_COLOR} !important;
}
.unlock-dialog .caps-lock-warning-label,
.unlock-dialog .login-dialog-message-warning {
    color: ${QS_TEXT_COLOR} !important;
    text-shadow: none !important;
}
/* <<< nebula-quick-settings-white <<< */
CSS
    fi
    if ! cmp -s "$tmp" "$css"; then
        cp -a "$css" "$css.bak-$(date +%Y%m%d-%H%M%S)"
        cp "$tmp" "$css"
        reload_shell_theme
        echo "  Quick Settings text override: $action ($css)"
    else
        echo "  Quick Settings text override: already $action"
    fi
    rm -f "$tmp"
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
    qs_text_css remove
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
# Brighter clear glass: light translucent controls, with white tile labels on
# dark pills added by the marker block below.
gs set org.gnome.shell.extensions.blur-my-shell.popup style-popup "$POPUP_STYLE"

# Dedicated pop-up pipeline (radius $POPUP_BLUR_RADIUS, lifted brightness,
# slight saturation + grain).
popup_pipeline apply

gnome-extensions enable "$UUID" 2>/dev/null || true
qs_text_css apply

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
echo "  Quick Settings text ($QS_TEXT_COLOR) = $(grep -cF "$QS_CSS_BEGIN" "$EXT_DIR/stylesheet.css" 2>/dev/null || echo 0) override block(s) in BMS stylesheet"
echo
echo "Done. On Wayland, log out and back in for the theme change to take effect."
echo "Lock-screen blur needs no logout: lock once with Super+L and it is there."
