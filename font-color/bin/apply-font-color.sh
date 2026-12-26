#!/usr/bin/env bash
#
# Make the system default text colour one lavender purple.
#
#   apply-font-color.sh              # GTK + GNOME Shell + terminals
#   apply-font-color.sh --no-gdm     # same, but skip the GDM hint
#   apply-font-color.sh --revert     # undo (except GDM)
#   apply-font-color.sh --gdm        # add the GDM login-screen text colour (sudo)
#   apply-font-color.sh --revert-gdm # remove the GDM text colour (sudo)
#
# Colour can be overridden:  TEXT_COLOR='#8F73BB' apply-font-color.sh
# Default: #aa79f7 (purple; replaces white/black foreground colours).
#
# What it changes:
#   * Matugen GTK templates -> future wallpaper/theme generations keep purple
#   * ~/.config/gtk-{3,4}.0/gtk.css (regenerated through Matugen)
#   * ~/.themes/*/gnome-shell/gnome-shell.css (foreground colours only)
#   * kitty.conf foreground
#   * a Ptyxis palette + the active profile palette
#
# Semantic colours (error red, success green, warning amber, accent button
# text) are deliberately left alone.
set -euo pipefail

TEXT_COLOR="${TEXT_COLOR:-#aa79f7}"
# Darker accent surface so #aa79f7 text stays legible on accent buttons.
ACCENT_BG_COLOR="${ACCENT_BG_COLOR:-#4A2068}"
MATUGEN_DIR="${MATUGEN_DIR:-$HOME/.config/matugen}"
SHELL_CSS="${THEME_DIR:-$HOME/.themes/Nebula-Glass/gnome-shell}/gnome-shell.css"
KITTY_CONF="${KITTY_CONF:-$HOME/.config/kitty/kitty.conf}"
PTYXIS_PALETTES="${PTYXIS_PALETTES:-$HOME/.local/share/org.gnome.Ptyxis/palettes}"
PTYXIS_PALETTE_NAME="nebula-purple"
PTYXIS_SCHEMA_DIR="${PTYXIS_SCHEMA_DIR:-/usr/share/glib-2.0/schemas}"
# Resolve symlinks: install.sh links this script into ~/.local/bin, so
# BASH_SOURCE points there, not into the repository.
SELF="$(readlink -f "${BASH_SOURCE[0]}")"
REPO_DIR="$(cd "$(dirname "$SELF")/../.." && pwd)"
GDM_CSS="${GDM_CSS:-/usr/share/gnome-shell/extensions/nebula-gdm-bg@local/gdm.css}"
MARK_BEGIN="/* >>> font-color >>> */"
MARK_END="/* <<< font-color <<< */"
SHELL_MARK="/* font-color: applied */"

log()  { printf '[font-color] %s\n' "$*"; }
warn() { printf '[font-color] WARNING: %s\n' "$*" >&2; }

require_color() {
    case "$TEXT_COLOR" in
        \#[0-9A-Fa-f][0-9A-Fa-f][0-9A-Fa-f][0-9A-Fa-f][0-9A-Fa-f][0-9A-Fa-f]) ;;
        *) echo "ERROR: TEXT_COLOR must look like #RRGGBB (got '$TEXT_COLOR')" >&2; exit 1 ;;
    esac
}

backup_once() {
    local file="$1"
    [ -e "$file" ] || return 0
    [ -e "$file.bak-fontcolor" ] && return 0
    cp -a "$file" "$file.bak-fontcolor"
    log "backup: $file.bak-fontcolor"
}

patch_matugen_templates() {
    local gtk3="$MATUGEN_DIR/templates/gtk-3.0/gtk.css"
    local gtk4="$MATUGEN_DIR/templates/gtk-4.0/gtk.css"

    for file in "$gtk3" "$gtk4"; do
        if [ ! -f "$file" ]; then
            warn "Matugen template not found: $file"
            continue
        fi
        backup_once "$file"
        TEXT_COLOR="$TEXT_COLOR" ACCENT_BG_COLOR="$ACCENT_BG_COLOR" perl -0pi -e '
            s/(\@define-color\s+(?:window|headerbar|card|secondary_sidebar|sidebar_row_active|sidebar|view|overview|popover|dialog|thumbnail|accent)_fg_color\s+)[^;]+;/$1$ENV{TEXT_COLOR};/g;
            s/(\@define-color\s+(?:on_surface_variant|inverse_on_surface|inverse_primary)\s+)[^;]+;/$1$ENV{TEXT_COLOR};/g;
            s/(\@define-color\s+(?:accent_color|accent_bg_color)\s+)[^;]+;/$1$ENV{ACCENT_BG_COLOR};/g;
        ' "$file"
    done

    # libadwaita 1.10 resolves text through CSS variables, not only named
    # colours, so write the variables too. It goes in the template so a
    # wallpaper-triggered Matugen run cannot drop it again.
    if [ -f "$gtk4" ]; then
        remove_marker_block "$gtk4"
        cat >> "$gtk4" <<EOF

$MARK_BEGIN
:root {
    --window-fg-color: $TEXT_COLOR;
    --view-fg-color: $TEXT_COLOR;
    --headerbar-fg-color: $TEXT_COLOR;
    --sidebar-fg-color: $TEXT_COLOR;
    --secondary-sidebar-fg-color: $TEXT_COLOR;
    --card-fg-color: $TEXT_COLOR;
    --dialog-fg-color: $TEXT_COLOR;
    --popover-fg-color: $TEXT_COLOR;
    --thumbnail-fg-color: $TEXT_COLOR;
    --overview-fg-color: $TEXT_COLOR;
    --sidebar-row-active-fg-color: $TEXT_COLOR;
    --accent-fg-color: $TEXT_COLOR;
    --on-surface-variant: $TEXT_COLOR;
    --inverse-on-surface: $TEXT_COLOR;
    --inverse-primary: $TEXT_COLOR;
    --accent-color: $ACCENT_BG_COLOR;
    --accent-bg-color: $ACCENT_BG_COLOR;
}
$MARK_END
EOF
        log "gtk4 template: added :root font-colour variables"
    fi
}

apply_gtk_current() {
    # Matugen may not be runnable right now (or the wallpaper has several
    # possible source colours). The templates are already patched for future
    # runs; add the same overrides to today's generated files.
    local gtk3="$HOME/.config/gtk-3.0/gtk.css"
    local gtk4="$HOME/.config/gtk-4.0/gtk.css"

    for css in "$gtk3" "$gtk4"; do
        [ -f "$css" ] || { warn "GTK stylesheet not found: $css"; continue; }
        if grep -qF "$MARK_BEGIN" "$css"; then
            # Already patched. Drop the old block, but keep the original
            # backup so --revert can restore the pre-font-colour file.
            remove_marker_block "$css"
        else
            # Fresh Matugen output (or first run): remember it as the file to
            # restore on revert.
            cp -a "$css" "$css.bak-fontcolor"
            log "backup: $css.bak-fontcolor"
        fi
        {
            printf '\n%s\n' "$MARK_BEGIN"
            for name in window view headerbar sidebar secondary_sidebar \
                        sidebar_row_active card dialog popover thumbnail \
                        overview accent; do
                printf '@define-color %s_fg_color %s;\n' "$name" "$TEXT_COLOR"
            done
            for name in on_surface_variant inverse_on_surface inverse_primary; do
                printf '@define-color %s %s;\n' "$name" "$TEXT_COLOR"
            done
            printf '@define-color accent_color %s;\n' "$ACCENT_BG_COLOR"
            printf '@define-color accent_bg_color %s;\n' "$ACCENT_BG_COLOR"
            if [ "$css" = "$gtk4" ]; then
                # GTK4/libadwaita 1.10 reads text colours through variables.
                printf ':root {\n'
                for name in window view headerbar sidebar secondary-sidebar \
                            card dialog popover thumbnail overview accent; do
                    printf '    --%s-fg-color: %s;\n' "$name" "$TEXT_COLOR"
                done
                printf '    --on-surface-variant: %s;\n' "$TEXT_COLOR"
                printf '    --inverse-on-surface: %s;\n' "$TEXT_COLOR"
                printf '    --inverse-primary: %s;\n' "$TEXT_COLOR"
                printf '    --accent-color: %s;\n' "$ACCENT_BG_COLOR"
                printf '    --accent-bg-color: %s;\n' "$ACCENT_BG_COLOR"
                printf '}\n'
            fi
            printf '%s\n' "$MARK_END"
        } >> "$css"
        log "gtk override appended: $css"
    done
}

patch_shell() {
    local helper="$REPO_DIR/font-color/bin/patch_shell_theme.py"
    local bak="$SHELL_CSS.bak-fontcolor"
    if [ ! -f "$SHELL_CSS" ]; then
        warn "shell stylesheet not found: $SHELL_CSS"
        return 0
    fi
    if [ -e "$bak" ] && { grep -qF "$SHELL_MARK" "$SHELL_CSS" \
        || { grep -qiF "$TEXT_COLOR" "$SHELL_CSS" && ! grep -qiF "$TEXT_COLOR" "$bak"; }; }; then
        # Already patched: start from the untouched stylesheet so a colour
        # change (TEXT_COLOR=...) is a clean remap.
        cp -a "$bak" "$SHELL_CSS"
    else
        # First run, or the theme was updated behind our back. Treat the
        # current file as the new original.
        cp -a "$SHELL_CSS" "$bak"
        log "backup: $bak"
    fi
    python3 "$helper" "$SHELL_CSS" "$TEXT_COLOR"
    printf '\n%s\n' "$SHELL_MARK" >> "$SHELL_CSS"
}

patch_kitty() {
    [ -f "$KITTY_CONF" ] || { log "kitty.conf not found; skipping kitty"; return 0; }
    if grep -qF "# >>> font-color >>>" "$KITTY_CONF"; then
        perl -0pi -e 's/\n?# >>> font-color >>>.*?# <<< font-color <<<\n?/\n/s' "$KITTY_CONF"
    fi
    cat >> "$KITTY_CONF" <<EOF

# >>> font-color >>>
foreground $TEXT_COLOR
# <<< font-color <<<
EOF
    log "kitty foreground -> $TEXT_COLOR"
}

ptyxis_profile_path() {
    GSETTINGS_SCHEMA_DIR="$PTYXIS_SCHEMA_DIR" gsettings get org.gnome.Ptyxis default-profile-uuid 2>/dev/null \
        | tr -d "'"
}

install_ptyxis_palette() {
    local uuid
    uuid="$(ptyxis_profile_path)"
    [ -n "$uuid" ] || { log "Ptyxis profile not found; skipping Ptyxis"; return 0; }

    mkdir -p "$PTYXIS_PALETTES"
    # The palette in the repo is the default colour; substitute TEXT_COLOR so
    # TEXT_COLOR=... works for terminals too.
    sed -e "s/^Foreground=.*/Foreground=$TEXT_COLOR/" \
        -e "s/^Cursor=.*/Cursor=$TEXT_COLOR/" \
        "$REPO_DIR/font-color/ptyxis/$PTYXIS_PALETTE_NAME.palette" \
        > "$PTYXIS_PALETTES/$PTYXIS_PALETTE_NAME.palette"
    chmod 644 "$PTYXIS_PALETTES/$PTYXIS_PALETTE_NAME.palette"
    GSETTINGS_SCHEMA_DIR="$PTYXIS_SCHEMA_DIR" \
        gsettings set "org.gnome.Ptyxis.Profile:/org/gnome/Ptyxis/Profiles/$uuid/" \
        palette "$PTYXIS_PALETTE_NAME"
    log "Ptyxis palette -> $PTYXIS_PALETTE_NAME"
}

revert_ptyxis_palette() {
    local uuid
    uuid="$(ptyxis_profile_path)"
    [ -n "$uuid" ] || return 0
    GSETTINGS_SCHEMA_DIR="$PTYXIS_SCHEMA_DIR" \
        gsettings set "org.gnome.Ptyxis.Profile:/org/gnome/Ptyxis/Profiles/$uuid/" \
        palette 'gnome' 2>/dev/null || true
    rm -f "$PTYXIS_PALETTES/$PTYXIS_PALETTE_NAME.palette"
    log "Ptyxis palette -> gnome"
}

remove_marker_block() {
    local file="$1"
    [ -f "$file" ] || return 0
    # Use {} delimiters: the marker itself contains '/'.
    perl -0pi -e "s{\n?\Q$MARK_BEGIN\E.*?\Q$MARK_END\E\n?}{\n}s" "$file"
}

revert_gtk() {
    local gtk3="$MATUGEN_DIR/templates/gtk-3.0/gtk.css"
    local gtk4="$MATUGEN_DIR/templates/gtk-4.0/gtk.css"

    for file in "$gtk3" "$gtk4"; do
        if [ -e "$file.bak-fontcolor" ]; then
            mv -f "$file.bak-fontcolor" "$file"
            log "restored template: $file"
        fi
        remove_marker_block "$file"
    done

    # Put the generated stylesheets back exactly as they were before the
    # first apply. If Matugen has regenerated them since, the backup is the
    # state from apply time - still a valid pre-font-colour stylesheet.
    for css in "$HOME/.config/gtk-3.0/gtk.css" "$HOME/.config/gtk-4.0/gtk.css"; do
        [ -f "$css" ] || continue
        if [ -e "$css.bak-fontcolor" ]; then
            mv -f "$css.bak-fontcolor" "$css"
            log "restored: $css"
        else
            remove_marker_block "$css"
        fi
    done
    log "GTK colours reverted"
}

revert_shell() {
    local bak="$SHELL_CSS.bak-fontcolor"
    if [ -e "$bak" ]; then
        mv -f "$bak" "$SHELL_CSS"
        log "restored shell theme"
    elif [ -f "$SHELL_CSS" ]; then
        # No backup, but at least remove our sentinel marker.
        perl -0pi -e "s/^\Q$SHELL_MARK\E\n?//m" "$SHELL_CSS"
        warn "no shell theme backup found; only the marker was removed"
    fi
}

revert_kitty() {
    [ -f "$KITTY_CONF" ] || return 0
    perl -0pi -e 's/\n?# >>> font-color >>>.*?# <<< font-color <<<\n?/\n/s' "$KITTY_CONF"
    log "kitty foreground override removed"
}

gdm_apply() {
    [ "$(id -u)" -eq 0 ] || { echo "ERROR: run with sudo: sudo $0 --gdm" >&2; exit 1; }
    [ -f "$GDM_CSS" ] || { echo "ERROR: $GDM_CSS not found (run set-gdm-blur.sh first)" >&2; exit 1; }
    remove_marker_block "$GDM_CSS"
    cat >> "$GDM_CSS" <<EOF

$MARK_BEGIN
/* The greeter's top bar and the login dialog are separate trees. */
stage,
stage *,
.login-dialog,
.login-dialog * {
  color: $TEXT_COLOR !important;
}
$MARK_END
EOF
    chmod 644 "$GDM_CSS"
    log "GDM login text -> $TEXT_COLOR (visible on next logout)"
}

gdm_revert() {
    [ "$(id -u)" -eq 0 ] || { echo "ERROR: run with sudo: sudo $0 --revert-gdm" >&2; exit 1; }
    [ -f "$GDM_CSS" ] || return 0
    perl -0pi -e "s{\n?\Q$MARK_BEGIN\E.*?\Q$MARK_END\E\n?}{\n}s" "$GDM_CSS"
    chmod 644 "$GDM_CSS"
    log "GDM login text colour removed"
}

case "${1:-}" in
    --gdm)
        require_color
        gdm_apply
        exit 0
        ;;
    --revert-gdm)
        gdm_revert
        exit 0
        ;;
    --revert)
        revert_shell
        revert_gtk
        revert_kitty
        revert_ptyxis_palette
        log "font colour reverted (GDM: sudo $0 --revert-gdm)"
        exit 0
        ;;
    ""|--no-gdm)
        ;;
    *)
        echo "Usage: $0 [--revert|--gdm|--revert-gdm|--no-gdm]" >&2
        exit 2
        ;;
esac

require_color
patch_matugen_templates
apply_gtk_current
patch_shell
patch_kitty
install_ptyxis_palette

log "done: default text colour is $TEXT_COLOR"
if [ "${1:-}" != "--no-gdm" ]; then
    log "GDM login text: sudo $0 --gdm"
fi
