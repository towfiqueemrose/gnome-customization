# GNOME Blur & Blue Text Customization

A personal, reversible blur + text-colour setup for **GNOME 51 on Wayland**:

- blurred overview and lock screen
- translucent app windows (Files, Settings, Ptyxis, kitty) with the **blurred wallpaper** behind them (not the windows stacked behind)
- brighter "clear glass" Quick Settings, calendar, notifications and dialogs
- a **dark glass top panel** (radius 14, near-black blurred bar so the blue text stays readable)
- blurred **GDM login screen** (blurred Nebula wallpaper)
- dock blur intentionally kept **off**
- a light blue **default text colour** (`#87b9fb`) across GTK apps,
  GNOME Shell, kitty, Ptyxis and the GDM login screen — error / success /
  warning and accent colours stay semantic

Everything is script-driven, idempotent, and has a matching revert. Settings
are stored in dconf, so they survive logout/reboot.

---

## Repository layout

```
gnome-customization/
├── install.sh                 # symlink scripts into ~/.local/bin + apply blur and text colour
├── uninstall.sh               # revert text colour/blur + remove symlinks
├── blur/
│   ├── bin/
│   │   ├── fix-overview-blur.sh   # overview/lock/apps/pop-up blur (apply + --revert)
│   │   └── set-gdm-blur.sh        # GDM login-screen blur (apply + --revert, needs sudo)
│   ├── settings/
│   │   └── blur-my-shell.dconf    # snapshot of the Blur My Shell settings (reference/backup)
│   └── gdm/                       # reference copies of what set-gdm-blur.sh generates
│       ├── 00-nebula-background
│       └── nebula-gdm-bg@local/{extension.js,gdm.css,metadata.json}
├── font-color/
│   ├── bin/
│   │   ├── apply-font-color.sh    # GTK + Shell + kitty/Ptyxis (apply/--revert/--gdm)
│   │   ├── fix-battery-icons.sh   # dynamic battery icons (charge level + charging bolt)
│   │   ├── fix-wifi-icons.sh      # blue Wi-Fi status icons (panel + Quick Settings)
│   │   └── patch_shell_theme.py   # remaps only `color:` rules in the shell theme
│   └── ptyxis/
│       └── nebula-purple.palette  # foreground-colour palette for Ptyxis
└── tools/
    ├── portal-screenshot.js       # take a screenshot through the XDG portal
    └── set-popup-pipeline.js      # live-tune the Quick Settings glass pipeline
```

Wallpapers and the shell theme are **not vendored** here (size/licensing);
see [Wallpaper](#3-wallpaper) and [Requirements](#requirements).

---

## Requirements

| Item | Notes |
|---|---|
| Fedora / GNOME Shell 51, Wayland | tested on Fedora 45 + GNOME 51.1 |
| [Blur My Shell](https://extensions.gnome.org/extension/3193/blur-my-shell/) | UUID `blur-my-shell@aunetx`, installed **and enabled** |
| User Themes extension | UUID `user-theme@gnome-shell-extensions.gcampax.github.com` |
| A GNOME Shell theme | default assumes **Nebula-Glass** at `~/.themes/Nebula-Glass/gnome-shell/gnome-shell.css`; override with `THEME_DIR` |
| `gjs`, `dconf`, `gsettings` | normally preinstalled |
| `python3`, `perl` | used by the text-colour script to patch the shell theme |
| [Matugen](https://github.com/InioX/matugen) | optional but recommended; keeps the blue text after wallpaper/theme changes |
| ImageMagick (`magick`) | optional; used to generate the GDM blur from the wallpaper |
| `sudo` | only for the GDM login-screen part |

Install the Fedora packages (gjs/dconf are usually already there):

```bash
sudo dnf install -y gjs dconf glib2 ImageMagick
```

Install and enable the extensions (Extension Manager / Flathub is easiest):

```bash
gnome-extensions enable blur-my-shell@aunetx
gnome-extensions enable user-theme@gnome-shell-extensions.gcampax.github.com
gsettings set org.gnome.shell.extensions.user-theme name 'Nebula-Glass'
```

> Using a different theme? Keep the shell theme's CSS path and run the script
> with `THEME_DIR=/path/to/theme/gnome-shell ./blur/bin/fix-overview-blur.sh`.

---

## New user — fresh machine setup

Follow these steps on a new machine/user. Nothing here assumes the username
`falcon`; paths use `$HOME` and `SUDO_USER`.

### 1. Clone the repository

```bash
git clone https://github.com/towfiqueemrose/gnome-customization.git
cd gnome-customization
chmod +x install.sh uninstall.sh blur/bin/*.sh font-color/bin/apply-font-color.sh
```

### 2. Install and enable the requirements

```bash
sudo dnf install -y gjs dconf glib2 ImageMagick python3 perl

# Blur My Shell + User Themes must be installed first (Extension Manager,
# Flathub, or extensions.gnome.org), then:
gnome-extensions enable blur-my-shell@aunetx
gnome-extensions enable user-theme@gnome-shell-extensions.gcampax.github.com
gsettings set org.gnome.shell.extensions.user-theme name 'Nebula-Glass'
```

### 3. Wallpaper

The wallpaper is not in this repo. Place the original Nebula wallpaper here:

```bash
mkdir -p ~/.local/share/backgrounds/nebula-glass
cp /path/to/nebula-1920x1080.png ~/.local/share/backgrounds/nebula-glass/
```

Set it as the desktop wallpaper (optional but matches the intended look):

```bash
gsettings set org.gnome.desktop.background picture-uri \
  "file://$HOME/.local/share/backgrounds/nebula-glass/nebula-1920x1080.png"
gsettings set org.gnome.desktop.background picture-uri-dark \
  "file://$HOME/.local/share/backgrounds/nebula-glass/nebula-1920x1080.png"
```

Generate the pre-blurred copy used by the GDM script (optional — the GDM
script does this automatically when ImageMagick and the original are present):

```bash
magick ~/.local/share/backgrounds/nebula-glass/nebula-1920x1080.png \
  -blur 0x22 -modulate 85,100,100 \
  ~/.local/share/backgrounds/nebula-glass/nebula-blur-1920x1080.png
```

### 4. Apply the in-session blur

```bash
./install.sh
```

This:

- backs up existing `~/.local/bin/fix-overview-blur.sh`,
  `~/.local/bin/set-gdm-blur.sh` and `~/.local/bin/apply-font-color.sh`
  (as `*.bak-<timestamp>`),
- symlinks them to this repository (edits here take effect immediately),
- applies the Blur My Shell settings and the theme CSS patch,
- applies the blue text colour to GTK, GNOME Shell and terminals.

### 5. Apply the GDM login-screen blur and text colour

```bash
sudo ./blur/bin/set-gdm-blur.sh
sudo ./font-color/bin/apply-font-color.sh --gdm
# or, after install.sh:
sudo ~/.local/bin/set-gdm-blur.sh
sudo ~/.local/bin/apply-font-color.sh --gdm
```

`set-gdm-blur.sh` copies the blurred wallpaper to
`/usr/share/backgrounds/nebula-glass/`, installs the GDM-only extension
`nebula-gdm-bg@local`, writes `/etc/dconf/db/gdm.d/00-nebula-background`, and
runs `dconf update`. The second command appends the blue text block to that
extension's `gdm.css`.

> Run the font command **after** `set-gdm-blur.sh`. The blur script preserves
> an existing font block, so re-running it later does not lose the blue text.

### 6. Log out / reboot

- Log out and back in: Wayland loads the theme CSS at session start.
- Reboot (or log out to GDM) to see the login-screen blur and blue text.

---

## Text colour in detail

The default colour is **`#87b9fb`**. White and black/dark foreground colours
are remapped to it (semantic status colours stay intact); accent buttons get a
darker accent surface (`#14263E`) so the same blue text stays readable.

```bash
# apply / re-apply (safe to run repeatedly)
~/.local/bin/apply-font-color.sh

# change the colour everywhere
TEXT_COLOR='#5B8FD9' ~/.local/bin/apply-font-color.sh

# revert the in-session part (GTK, Shell, kitty, Ptyxis)
~/.local/bin/apply-font-color.sh --revert

# GDM login screen (needs root, run after set-gdm-blur.sh)
sudo ~/.local/bin/apply-font-color.sh --gdm
sudo ~/.local/bin/apply-font-color.sh --revert-gdm

# battery icon (dynamic level + charging bolt; --revert restores originals)
~/.local/bin/fix-battery-icons.sh
~/.local/bin/fix-battery-icons.sh --revert

# Wi-Fi icon colour (panel + Quick Settings; --revert restores originals)
~/.local/bin/fix-wifi-icons.sh
~/.local/bin/fix-wifi-icons.sh --revert
```

What it touches:

| Area | File / mechanism |
|---|---|
| GTK3 apps | `@define-color *_fg_color` + `* { color: #87b9fb !important; text-shadow: none !important; }` in `~/.config/gtk-3.0/gtk.css` (beats the active GTK theme) |
| GTK4 / libadwaita | `@define-color` + `:root { --*-fg-color }` + the same global `!important` rule in `~/.config/gtk-4.0/gtk.css` |
| Future wallpaper/theme changes | the Matugen GTK templates are edited too, so regeneration keeps blue |
| GNOME Shell | all white/black `color:` values in `~/.themes/<theme>/gnome-shell/gnome-shell.css` and extension stylesheets (Blur My Shell, dash-to-dock, clipboard-indicator overrides), plus `text-shadow: none` |
| kitty | `foreground` block appended to `~/.config/kitty/kitty.conf` |
| Ptyxis | `~/.local/share/org.gnome.Ptyxis/palettes/nebula-purple.palette` + the active profile's `palette` key |
| GDM | font block in `nebula-gdm-bg@local/gdm.css` |

Deliberately **not** changed:

- `error` / `destructive` red, `success` green, warning amber (`#cd9309`)
- the privacy indicator (`#ff7800`)
- background, border and shadow colours (only `color:` foregrounds are remapped, and `text-shadow` is set to `none`)

### Battery icon

GNOME Shell picks `battery-level-<10% step>[-charging|-plugged-in]-symbolic`
(or `battery-level-100-charged-symbolic` when full/charging at 100%) from
UPower. `fix-battery-icons.sh` replaces the `Futuristic-Glass` battery SVGs
with Adwaita-shaped compound paths that survive Shell's symbolic recolor,
with the charge-level bar dimmed (`opacity 0.45`) and the frame / bolt / plug
bright `#87b9fb`. Originals are kept as `*.bak-battery` for `--revert`.

### Wi-Fi icon

`Futuristic-Glass`'s `network-wireless-signal-*-symbolic.svg` files hardcode
`.c{color:#fcfcfc}` and draw the signal arcs with `stroke="currentColor"`.
Shell's symbolic loader forces `fill: <foreground> !important`, so the filled
dot/diamond turned blue while the stroked arcs stayed white. `fix-wifi-icons.sh`
sets the hardcoded colour to `#87b9fb` in all sizes (16/22/24/32/48/scalable)
so the whole icon matches the text colour in the top panel and Quick Settings.
Originals are kept as `*.bak-wifi` for `--revert`; switching the icon theme
(e.g. Adwaita → Futuristic-Glass) refreshes any cached panel icon.

### Quick Settings button borders

`fix-overview-blur.sh` gives every Quick Settings tile and action button a
blue border: dimmed `rgba(135, 185, 251, 0.28)` for disabled tiles,
`0.65` for enabled (`:checked`) tiles and `0.45` for action buttons, brightening
on hover/focus/active. Tiles/action icons are also forced to symbolic blue so
the Wi-Fi and other status icons never stay white.

Persistence:

- The GTK templates under `~/.config/matugen/templates/` are edited in place.
  A wallpaper change runs Matugen again and the new `gtk-3.0/gtk.css` /
  `gtk-4.0/gtk.css` still contain the blue foreground.
- The shell theme is a static file, so a **theme reinstall/update** overwrites
  it; re-run `apply-font-color.sh` after such an update.
- Everything else survives logout/reboot because the files persist.

---

## Verify

Visual checklist:

- `Super` → overview background is blurred
- `Super+L` → lock screen is blurred
- Files / Settings / Ptyxis → translucent window, blurred **wallpaper** behind it
  (another window behind them does **not** show through)
- `Super+S` → Quick Settings is bright frosted glass
- log out → GDM shows the blurred Nebula wallpaper
- top panel is **darkly** blurred — a black-glass strip, not the default heavy blur
- dock is **not** blurred
- Files / Settings / Text Editor → labels and body text are #87b9fb blue
- panel clock, overview labels, Quick Settings, notifications → blue
- new kitty / Ptyxis window → blue default text
- error / success / warning text → still red / green / amber
- lock screen (`Super+L`) → deep navy/blue backdrop, clock, user label, password field, buttons and notifications
- GDM login screen → blue login text

Command-line check:

```bash
# GTK overrides are present
grep -c '87b9fb' ~/.config/gtk-3.0/gtk.css ~/.config/gtk-4.0/gtk.css
# shell theme has no white/black foreground left (semantic colours excluded)
grep -cEi '^\s*color:\s*(#ffffff|#fafafb|#000000|white|black)' \
  ~/.themes/Nebula-Glass/gnome-shell/gnome-shell.css   # 0
# terminal palette
gsettings --schemadir /usr/share/glib-2.0/schemas get \
  org.gnome.Ptyxis.Profile:/org/gnome/Ptyxis/Profiles/<uuid>/ palette
```

Blur command-line check:

```bash
D="$HOME/.local/share/gnome-shell/extensions/blur-my-shell@aunetx/schemas"
GSETTINGS_SCHEMA_DIR="$D" gsettings get org.gnome.shell.extensions.blur-my-shell.applications pipeline   # 'pipeline_apps_soft'
GSETTINGS_SCHEMA_DIR="$D" gsettings get org.gnome.shell.extensions.blur-my-shell.applications static-blur  # true
GSETTINGS_SCHEMA_DIR="$D" gsettings get org.gnome.shell.extensions.blur-my-shell.popup pipeline          # 'pipeline_popup_glass'
GSETTINGS_SCHEMA_DIR="$D" gsettings get org.gnome.shell.extensions.blur-my-shell.popup style-popup       # 0
GSETTINGS_SCHEMA_DIR="$D" gsettings get org.gnome.shell.extensions.blur-my-shell.panel blur              # true
GSETTINGS_SCHEMA_DIR="$D" gsettings get org.gnome.shell.extensions.blur-my-shell.panel pipeline          # 'pipeline_panel_soft'
GSETTINGS_SCHEMA_DIR="$D" gsettings get org.gnome.shell.extensions.blur-my-shell.panel style-panel       # 2 (dark panel)
GSETTINGS_SCHEMA_DIR="$D" gsettings get org.gnome.shell.extensions.blur-my-shell.dash-to-dock blur       # false
```

---

## What gets changed

### Blur My Shell settings

| Key | Value | Effect |
|---|---|---|
| `overview.blur` | `true` | blurred overview |
| `lockscreen.blur` | `true` | blurred lock screen |
| `applications.blur` | `true` | app-window blur on |
| `applications.enable-all` | `false` | only the whitelist |
| `applications.whitelist` | Nautilus, Settings, gnome-control-center, Ptyxis, kitty | target windows |
| `applications.opacity` | `200` | translucent windows (~78%) |
| `applications.dynamic-opacity` | `false` | focused window stays frosted |
| `applications.static-blur` | `true` | blur a **wallpaper copy**, not windows behind |
| `applications.pipeline` | `pipeline_apps_soft` | radius 18, brightness 0.6 |
| `popup.blur` | `true` | Quick Settings/calendar/notifications/dialogs |
| `popup.override-background` | `true` | drop the stock opaque panel background |
| `popup.style-popup` | `0` | light translucent controls, with a marker block in BMS's `stylesheet.css` that keeps tile labels/icons `#87b9fb` on dark translucent pills (active tiles get a darker navy fill) |
| `popup.pipeline` | `pipeline_popup_glass` | radius 26, brightness 1.0, +0.07 lift, sat 1.12, subtle grain |
| `panel.blur` | `true` | dark glass blur on the top panel |
| `panel.pipeline` | `pipeline_panel_soft` | radius 14, brightness 0.45 (soft and dark; the default radius is 30) |
| `panel.style-panel` | `2` | dark panel — a translucent near-black overlay over the blur, keeping text readable |
| `panel.static-blur` | `false` | blur what is behind (a maximized window blurs too) |
| `dash-to-dock.blur` | `false` | dock stays flat |

### Files touched

| Path | What |
|---|---|
| `~/.local/bin/fix-overview-blur.sh` | symlink to this repo |
| `~/.local/bin/set-gdm-blur.sh` | symlink to this repo |
| `~/.local/bin/apply-font-color.sh` | symlink to this repo |
| `~/.local/share/gnome-shell/extensions/blur-my-shell@aunetx/stylesheet.css` | marker block `/* >>> nebula-quick-settings-white >>> */` giving Quick Settings disabled buttons a deep `#14263E` fill with dimmed text (deepening on hover) and enabled buttons the same `#14263E` fill with a blue border, giving Power Off and other Quick Settings submenus (`quick-toggle-menu`), Power Off / Restart / Log Out confirmation dialogs (`modal-dialog.end-session-dialog`), and top-bar clipboard/language popups (`popup-menu-content`) the same solid `#14263E` fill with a blue border and `#87b9fb` items, giving notification / calendar event / weather / world-clocks cards a dark navy background (`rgba(18, 28, 46, 0.86)`) with a soft blue border so `#87b9fb` text stays visible, changing the calendar's today date circle and the volume/brightness slider fills to `#87b9fb` (backup `*.bak-*`) |
| `~/.themes/<theme>/gnome-shell/gnome-shell.css` | `#overviewGroup` background → `transparent` and foreground `color:` → blue (backups kept as `*.bak-*`, `*.bak-fontcolor`) |
| `~/.config/gtk-3.0/gtk.css` | `@define-color *_fg_color` blue overrides (backup `.bak-fontcolor`) |
| `~/.config/gtk-4.0/gtk.css` | named colours + `:root { --*-fg-color }` blue overrides (backup `.bak-fontcolor`) |
| `~/.config/matugen/templates/gtk-{3,4}.0/gtk.css` | template foreground colours → blue (backup `.bak-fontcolor`) |
| `~/.config/kitty/kitty.conf` | `# >>> font-color >>>` foreground block |
| `~/.local/share/org.gnome.Ptyxis/palettes/nebula-purple.palette` | Ptyxis palette; profile `palette=nebula-purple` |
| `/usr/share/backgrounds/nebula-glass/nebula-blur-1920x1080.png` | blurred GDM wallpaper |
| `/usr/share/gnome-shell/extensions/nebula-gdm-bg@local/` | GDM-only extension; `gdm.css` also holds the font block |
| `/etc/dconf/db/gdm.d/00-nebula-background` | GDM wallpaper + extension enablement |

### Why "static blur" for app windows

GNOME/Wayland cannot blur the live windows behind another window. With
`static-blur=true`, Blur My Shell blurs a copy of the wallpaper and places it
behind the translated window — so only the blurred wallpaper shows through,
never the app underneath.

The top panel deliberately uses **dynamic** blur instead: it is a thin strip and
should blur whatever is directly behind it, so a maximized window under the
panel still looks right.

---

## Tuning

Edit the variables at the top of `blur/bin/fix-overview-blur.sh` and run it
again (it is idempotent):

```bash
APPS_OPACITY=200          # lower = more transparent, higher = more readable
APPS_BLUR_RADIUS=18       # lower = sharper wallpaper behind apps

POPUP_BLUR_RADIUS=26      # Quick Settings blur softness
POPUP_BRIGHTNESS=1.0      # 1.0 leaves the wallpaper as-is
POPUP_BRIGHTNESS_SHIFT=0.07
POPUP_SATURATION=1.12
POPUP_NOISE=0.03
POPUP_STYLE=0             # 0 = light controls (readable on bright glass), 2 = dark controls

PANEL_BLUR_RADIUS=14      # top panel: 30 = default, lower = less blur
PANEL_BRIGHTNESS=0.45     # 1.0 = wallpaper as-is, lower = darker (black glass)
PANEL_STYLE=2             # 0 = transparent, 2 = dark panel, 4 = automatic light/dark
                          # the dark overlay is what makes the blue text readable
                          # on bright wallpapers
```

Quick live tweak of the pop-up pipeline (no script edit):

```bash
D="$HOME/.local/share/gnome-shell/extensions/blur-my-shell@aunetx/schemas"
GSETTINGS_SCHEMA_DIR="$D" \
  P_RADIUS=26 P_BRIGHT=1.0 P_SHIFT=0.07 P_SAT=1.12 P_TINT=0 P_NOISE=0.03 \
  gjs -m tools/set-popup-pipeline.js
```

`P_TINT` (0–1) adds a white veil if you want a milkier glass. `P_DRY=1` only
prints the parameters.

---

## Revert / uninstall

```bash
# text colour -> original (GTK, Shell, kitty, Ptyxis)
~/.local/bin/apply-font-color.sh --revert

# in-session blur -> original opaque look, theme CSS restored
~/.local/bin/fix-overview-blur.sh --revert

# GDM login screen -> original text colour, then stock GDM
sudo ~/.local/bin/apply-font-color.sh --revert-gdm
sudo ~/.local/bin/set-gdm-blur.sh --revert

# do both in-session reverts and remove the symlinks
# (GDM revert commands are printed for you)
./uninstall.sh
```

Run the text-colour revert **before** the blur revert. The font script's shell
backup was taken after the blur patch, so that order preserves `#overviewGroup`
for the blur revert to restore.

Advanced: the repo also contains a snapshot of the Blur My Shell dconf
settings. Loading it overwrites your current BMS settings:

```bash
dconf load /org/gnome/shell/extensions/blur-my-shell/ < blur/settings/blur-my-shell.dconf
```

---

## Troubleshooting

- **`gsettings` cannot find the Blur My Shell schema** — pass the schema dir:
  `GSETTINGS_SCHEMA_DIR="$HOME/.local/share/gnome-shell/extensions/blur-my-shell@aunetx/schemas"`.
- **Changed extension code but nothing happened** — GNOME Shell caches extension
  JS; log out/in. Plain `gsettings` changes apply live.
- **Theme update removed the overview blur** — the update overwrote
  `gnome-shell.css`; run `fix-overview-blur.sh` again.
- **Theme update removed the blue text** — the same overwrite; run
  `apply-font-color.sh` again. It detects the fresh file and re-backups it.
- **A GTK app still shows white text** — GTK CSS is read at app start; close and
  reopen the app. Flatpak/Snap apps may ignore user GTK CSS entirely.
- **Wallpaper change reset the GTK colours** — the Matugen templates were
  patched, so it should keep blue. If an update replaced the templates, run
  `apply-font-color.sh` once more.
- **Blue is light, so it needs a dark surface** — `#87b9fb` is tuned for the
  dark Nebula theme. Use `TEXT_COLOR='#5B8FD9'` or a darker blue if needed.
- **GDM change not visible** — log out/reboot. The GDM CSS is loaded at greeter
  start; `set-gdm-blur.sh` runs `dconf update` for you. Re-run
  `apply-font-color.sh --gdm` after any `set-gdm-blur.sh` run.
- **Blur My Shell update reset the settings** — re-run
  `fix-overview-blur.sh`; the custom pipelines live in dconf and are re-created.
- **App window shows the window behind it** — make sure
  `applications.static-blur` is `true` (see Verify).
- **Wayland limitation** — there is no live backdrop blur of other windows;
  the app-window effect is a translucent window over the blurred wallpaper.

---

## Limitations

- **Web content** (Firefox/Chrome pages), **Electron apps** (VS Code, Spotify,
  Discord) and apps with their own hardcoded theme keep their own text colours.
  Only the app's GTK chrome changes.
- **Flatpak / Snap** apps often have a private `XDG_CONFIG_HOME`, so they may
  not read `~/.config/gtk-{3,4}.0/gtk.css`.
- **Qt apps** only follow the colour if they are configured to use the GTK
  palette (`QT_QPA_PLATFORMTHEME=gtk3` / `qt5ct`).
- **Light surfaces**: `#87b9fb` has roughly 2:1 contrast on white. Our dark
  pills and accent surfaces keep it readable; light dialogs in apps that ignore
  `~/.config/gtk-{3,4}.0/gtk.css` may still show their own text colour.
- **GDM** needs root and a logout/reboot to reload the greeter CSS.
- **Shell theme updates** overwrite `gnome-shell.css`; re-run
  `apply-font-color.sh`.

---

## Adding more customizations

1. Put scripts in `blur/bin/` or `font-color/bin/` (and add them to
   `install.sh` if they should be symlinked into `~/.local/bin`).
2. Put exported settings/snapshots in `blur/settings/` or `font-color/`.
3. Document the new behaviour in the tables above and keep apply + `--revert`
   in sync.
4. `git add -A && git commit -m "..." && git push`.

Because the installed commands are symlinks to this repo, editing a script here
takes effect the next time it is run.
