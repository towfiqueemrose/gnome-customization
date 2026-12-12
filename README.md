# GNOME Blur Customization

A personal, reversible blur setup for **GNOME 51 on Wayland**:

- blurred overview and lock screen
- translucent app windows (Files, Settings, Ptyxis, kitty) with the **blurred wallpaper** behind them (not the windows stacked behind)
- brighter "clear glass" Quick Settings, calendar, notifications and dialogs
- a light, soft-focus **top panel** (radius 14 instead of the default 30)
- blurred **GDM login screen** (blurred Nebula wallpaper)
- dock blur intentionally kept **off**

Everything is script-driven, idempotent, and has a matching revert. Settings
are stored in dconf, so they survive logout/reboot.

---

## Repository layout

```
gnome-customization/
├── install.sh                 # symlink scripts into ~/.local/bin + apply in-session blur
├── uninstall.sh               # revert in-session blur + remove symlinks
├── blur/
│   ├── bin/
│   │   ├── fix-overview-blur.sh   # overview/lock/apps/pop-up blur (apply + --revert)
│   │   └── set-gdm-blur.sh        # GDM login-screen blur (apply + --revert, needs sudo)
│   ├── settings/
│   │   └── blur-my-shell.dconf    # snapshot of the Blur My Shell settings (reference/backup)
│   └── gdm/                       # reference copies of what set-gdm-blur.sh generates
│       ├── 00-nebula-background
│       └── nebula-gdm-bg@local/{extension.js,gdm.css,metadata.json}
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
chmod +x install.sh uninstall.sh blur/bin/*.sh
```

### 2. Install and enable the requirements

```bash
sudo dnf install -y gjs dconf glib2 ImageMagick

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

- backs up existing `~/.local/bin/fix-overview-blur.sh` and
  `~/.local/bin/set-gdm-blur.sh` (as `*.bak-<timestamp>`),
- symlinks them to this repository (edits here take effect immediately),
- applies the Blur My Shell settings and the theme CSS patch.

### 5. Apply the GDM login-screen blur

```bash
sudo ./blur/bin/set-gdm-blur.sh
# or, after install.sh:
sudo ~/.local/bin/set-gdm-blur.sh
```

It copies the blurred wallpaper to `/usr/share/backgrounds/nebula-glass/`,
installs the GDM-only extension `nebula-gdm-bg@local`, writes
`/etc/dconf/db/gdm.d/00-nebula-background`, and runs `dconf update`.

### 6. Log out / reboot

- Log out and back in: Wayland loads the theme CSS at session start.
- Reboot (or log out to GDM) to see the login-screen blur.

---

## Verify

Visual checklist:

- `Super` → overview background is blurred
- `Super+L` → lock screen is blurred
- Files / Settings / Ptyxis → translucent window, blurred **wallpaper** behind it
  (another window behind them does **not** show through)
- `Super+S` → Quick Settings is bright frosted glass
- log out → GDM shows the blurred Nebula wallpaper
- top panel is **lightly** blurred (not the default heavy blur)
- dock is **not** blurred

Command-line check:

```bash
D="$HOME/.local/share/gnome-shell/extensions/blur-my-shell@aunetx/schemas"
GSETTINGS_SCHEMA_DIR="$D" gsettings get org.gnome.shell.extensions.blur-my-shell.applications pipeline   # 'pipeline_apps_soft'
GSETTINGS_SCHEMA_DIR="$D" gsettings get org.gnome.shell.extensions.blur-my-shell.applications static-blur  # true
GSETTINGS_SCHEMA_DIR="$D" gsettings get org.gnome.shell.extensions.blur-my-shell.popup pipeline          # 'pipeline_popup_glass'
GSETTINGS_SCHEMA_DIR="$D" gsettings get org.gnome.shell.extensions.blur-my-shell.popup style-popup       # 0
GSETTINGS_SCHEMA_DIR="$D" gsettings get org.gnome.shell.extensions.blur-my-shell.panel blur              # true
GSETTINGS_SCHEMA_DIR="$D" gsettings get org.gnome.shell.extensions.blur-my-shell.panel pipeline          # 'pipeline_panel_soft'
GSETTINGS_SCHEMA_DIR="$D" gsettings get org.gnome.shell.extensions.blur-my-shell.panel style-panel       # 0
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
| `popup.style-popup` | `0` | transparent style — let the glass show |
| `popup.pipeline` | `pipeline_popup_glass` | radius 26, brightness 1.0, +0.07 lift, sat 1.12, subtle grain |
| `panel.blur` | `true` | light blur on the top panel |
| `panel.pipeline` | `pipeline_panel_soft` | radius 14, brightness 0.72 (softer than the default 30) |
| `panel.style-panel` | `0` | transparent panel — the blur itself is the background |
| `panel.static-blur` | `false` | blur what is behind (a maximized window blurs too) |
| `dash-to-dock.blur` | `false` | dock stays flat |

### Files touched

| Path | What |
|---|---|
| `~/.local/bin/fix-overview-blur.sh` | symlink to this repo |
| `~/.local/bin/set-gdm-blur.sh` | symlink to this repo |
| `~/.themes/<theme>/gnome-shell/gnome-shell.css` | `#overviewGroup` background → `transparent` (backup kept as `*.bak-*`) |
| `/usr/share/backgrounds/nebula-glass/nebula-blur-1920x1080.png` | blurred GDM wallpaper |
| `/usr/share/gnome-shell/extensions/nebula-gdm-bg@local/` | GDM-only extension |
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
POPUP_STYLE=0             # 0 = clear glass, 3 = dark overlay

PANEL_BLUR_RADIUS=14      # top panel: 30 = default, lower = less blur
PANEL_BRIGHTNESS=0.72     # 1.0 = wallpaper as-is, lower = darker
PANEL_STYLE=0             # 0 = transparent panel, 4 = automatic dark/light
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
# in-session blur -> original opaque look, theme CSS restored
~/.local/bin/fix-overview-blur.sh --revert

# GDM login screen -> stock GDM
sudo ~/.local/bin/set-gdm-blur.sh --revert

# remove the symlinks too (keeps *.bak-* backups)
./uninstall.sh
```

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
- **GDM change not visible** — log out/reboot. The GDM CSS is loaded at greeter
  start; `set-gdm-blur.sh` runs `dconf update` for you.
- **Blur My Shell update reset the settings** — re-run
  `fix-overview-blur.sh`; the custom pipelines live in dconf and are re-created.
- **App window shows the window behind it** — make sure
  `applications.static-blur` is `true` (see Verify).
- **Wayland limitation** — there is no live backdrop blur of other windows;
  the app-window effect is a translucent window over the blurred wallpaper.

---

## Adding more customizations

1. Put scripts in `blur/bin/` (and add them to `install.sh` if they should be
   symlinked into `~/.local/bin`).
2. Put exported settings/snapshots in `blur/settings/`.
3. Document the new behaviour in the tables above and keep apply + `--revert`
   in sync.
4. `git add -A && git commit -m "..." && git push`.

Because the installed commands are symlinks to this repo, editing a script here
takes effect the next time it is run.
