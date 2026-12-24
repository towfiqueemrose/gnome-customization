# GNOME Blur & Purple Text Customization

A personal, reversible blur + text-colour setup for **GNOME 51 on Wayland**:

- blurred overview and lock screen
- translucent app windows (Files, Settings, Ptyxis, kitty) with the **blurred wallpaper** behind them (not the windows stacked behind)
- brighter "clear glass" Quick Settings, calendar, notifications and dialogs
- a **softened modal-dialog dim** so the wallpaper behind Power Off / Log Out stays visible instead of turning almost black
- a **dark glass top panel** (radius 14, near-black blurred bar so the lavender text stays readable)
- blurred **GDM login screen** (blurred Nebula wallpaper)
- dock blur intentionally kept **off**
- a lavender-purple **default text colour** (`#8F73BB`) across GTK apps,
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
│   ├── extensions/
│   │   └── nebula-soft-dialogs@local/{extension.js,metadata.json}
│   │                              # lightens GNOME 51's radial modal-dialog dimming
│   └── gdm/                       # reference copies of what set-gdm-blur.sh generates
│       ├── 00-nebula-background
│       └── nebula-gdm-bg@local/{extension.js,gdm.css,metadata.json}
├── font-color/
│   ├── bin/
│   │   ├── apply-font-color.sh    # GTK + Shell + kitty/Ptyxis (apply/--revert/--gdm)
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
| [Matugen](https://github.com/InioX/matugen) | optional but recommended; keeps the purple text after wallpaper/theme changes |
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
- applies the lavender text colour to GTK, GNOME Shell and terminals.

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
runs `dconf update`. The second command appends the purple text block to that
extension's `gdm.css`.

> Run the font command **after** `set-gdm-blur.sh`. The blur script preserves
> an existing font block, so re-running it later does not lose the purple text.

### 6. Log out / reboot

- Log out and back in: Wayland loads the theme CSS at session start.
- Reboot (or log out to GDM) to see the login-screen blur and purple text.

---

## Text colour in detail

The default colour is **`#8F73BB`** (a brighter sample from the reference
screenshot; the flat interior of that image is `#7D64AD`).

```bash
# apply / re-apply (safe to run repeatedly)
~/.local/bin/apply-font-color.sh

# change the colour everywhere
TEXT_COLOR='#7D64AD' ~/.local/bin/apply-font-color.sh

# revert the in-session part (GTK, Shell, kitty, Ptyxis)
~/.local/bin/apply-font-color.sh --revert

# GDM login screen (needs root, run after set-gdm-blur.sh)
sudo ~/.local/bin/apply-font-color.sh --gdm
sudo ~/.local/bin/apply-font-color.sh --revert-gdm
```

What it touches:

| Area | File / mechanism |
|---|---|
| GTK3 apps | `@define-color *_fg_color` overrides in `~/.config/gtk-3.0/gtk.css` |
| GTK4 / libadwaita | `@define-color` + `:root { --*-fg-color }` in `~/.config/gtk-4.0/gtk.css` |
| Future wallpaper/theme changes | the Matugen GTK templates are edited too, so regeneration keeps purple |
| GNOME Shell | `color:` values in `~/.themes/<theme>/gnome-shell/gnome-shell.css` (panel, overview, Quick Settings, notifications, lock screen) |
| kitty | `foreground` block appended to `~/.config/kitty/kitty.conf` |
| Ptyxis | `~/.local/share/org.gnome.Ptyxis/palettes/nebula-purple.palette` + the active profile's `palette` key |
| GDM | font block in `nebula-gdm-bg@local/gdm.css` |

Deliberately **not** changed:

- `error` / `destructive` red, `success` green, warning amber (`#cd9309`)
- accent / accent-foreground colours (button text on coloured backgrounds)
- the privacy indicator (`#ff7800`)
- dark text that sits on a light surface (checked screenshot buttons, the
  custom cyan→violet login button) — purple there would lose contrast

Persistence:

- The GTK templates under `~/.config/matugen/templates/` are edited in place.
  A wallpaper change runs Matugen again and the new `gtk-3.0/gtk.css` /
  `gtk-4.0/gtk.css` still contain the purple foreground.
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
- `Super+S` → Quick Settings is bright frosted glass with readable inactive tiles
- Power Off / Log Out dialog → background is gently dimmed, not almost black
- log out → GDM shows the blurred Nebula wallpaper
- top panel is **darkly** blurred — a black-glass strip, not the default heavy blur
- dock is **not** blurred
- Files / Settings / Text Editor → labels and body text are lavender purple
- panel clock, overview labels, Quick Settings, notifications → purple
- new kitty / Ptyxis window → purple default text
- error / success / warning text → still red / green / amber
- lock screen (`Super+L`) → purple text on the blurred wallpaper
- GDM login screen → purple login text

Command-line check:

```bash
# GTK overrides are present
grep -c '8F73BB' ~/.config/gtk-3.0/gtk.css ~/.config/gtk-4.0/gtk.css
# shell theme has no white foreground left (accent/warning excluded)
grep -cE '^\s*color:\s*(#ffffff|#fafafb|white)' \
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
# soft-dialog-dim extension is enabled (loads on the next login if newly installed)
gnome-extensions info nebula-soft-dialogs@local | grep -E 'Enabled|State'
```

> The `nebula-soft-dialogs@local` extension is installed into
> `~/.local/share/gnome-shell/extensions/` and added to
> `org.gnome.shell enabled-extensions`. GNOME Shell only scans for new
> extensions at login, so log out and back in once after the first install.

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
| `popup.style-popup` | `0` | light translucent controls (dark text/icons) — prevents white-on-white text on bright/white glass |
| `popup.pipeline` | `pipeline_popup_glass` | radius 26, brightness 1.0, +0.07 lift, sat 1.12, subtle grain |
| `panel.blur` | `true` | dark glass blur on the top panel |
| `panel.pipeline` | `pipeline_panel_soft` | radius 14, brightness 0.45 (soft and dark; the default radius is 30) |
| `panel.style-panel` | `2` | dark panel — a translucent near-black overlay over the blur, keeping text readable |
| `panel.static-blur` | `false` | blur what is behind (a maximized window blurs too) |
| `dash-to-dock.blur` | `false` | dock stays flat |

### Modal-dialog dimming (shell extension)

GNOME Shell 51 draws a shader vignette over modal dialogs (Power Off, Log Out,
etc.) with hard-coded `brightness 0.5` and `sharpness 0.7`. That keeps only
~50% of the wallpaper in the centre and ~15% in the corners, which looks almost
black behind the dialog. `blur/extensions/nebula-soft-dialogs@local/extension.js`
patches `Lightbox.prototype.lightOn` to use `brightness 0.88` / `sharpness 0.25`
so the background stays clearly visible while still gently dimmed behind the dialog.
Tune the two constants at the top of `extension.js` and log out/in to reload.

### Files touched

| Path | What |
|---|---|
| `~/.local/share/gnome-shell/extensions/nebula-soft-dialogs@local/` | installed from `blur/extensions/`; enabled in `org.gnome.shell enabled-extensions` |
| `~/.local/bin/fix-overview-blur.sh` | symlink to this repo |
| `~/.local/bin/set-gdm-blur.sh` | symlink to this repo |
| `~/.local/bin/apply-font-color.sh` | symlink to this repo |
| `~/.themes/<theme>/gnome-shell/gnome-shell.css` | `#overviewGroup` background → `transparent` and foreground `color:` → purple (backups kept as `*.bak-*`, `*.bak-fontcolor`) |
| `~/.config/gtk-3.0/gtk.css` | `@define-color *_fg_color` purple overrides (backup `.bak-fontcolor`) |
| `~/.config/gtk-4.0/gtk.css` | named colours + `:root { --*-fg-color }` purple overrides (backup `.bak-fontcolor`) |
| `~/.config/matugen/templates/gtk-{3,4}.0/gtk.css` | template foreground colours → purple (backup `.bak-fontcolor`) |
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
                          # the dark overlay is what makes the purple text readable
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
- **Power Off / Log Out background is still very dark** — first confirm
  `gnome-extensions info nebula-soft-dialogs@local` says Enabled; a newly
  installed extension only starts after logging out and back in. Tune
  `BRIGHTNESS` / `SHARPNESS` in `blur/extensions/nebula-soft-dialogs@local/extension.js`
  (higher `BRIGHTNESS`, lower `SHARPNESS` = lighter background), then re-run
  `fix-overview-blur.sh` and log out/in.
- **Theme update removed the overview blur** — the update overwrote
  `gnome-shell.css`; run `fix-overview-blur.sh` again.
- **Theme update removed the purple text** — the same overwrite; run
  `apply-font-color.sh` again. It detects the fresh file and re-backups it.
- **A GTK app still shows white text** — GTK CSS is read at app start; close and
  reopen the app. Flatpak/Snap apps may ignore user GTK CSS entirely.
- **Wallpaper change reset the GTK colours** — the Matugen templates were
  patched, so it should keep purple. If an update replaced the templates, run
  `apply-font-color.sh` once more.
- **Purple is hard to read on a light background** — `#8F73BB` is tuned for the
  dark Nebula theme. Use `TEXT_COLOR='#7D64AD'` or a darker purple if needed.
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
- **Light surfaces**: `#8F73BB` has roughly 3.3:1 contrast on white. It is fine
  on the dark Nebula theme but low-contrast on light dialogs. Semantic and
  dark-on-light colours are intentionally left alone.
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
