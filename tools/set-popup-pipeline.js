// Live-tune the Quick Settings / popup glass pipeline without touching the
// rest of Blur My Shell. Handy while experimenting; the canonical values live
// in blur/bin/fix-overview-blur.sh.
//
// Usage (needs the extension's schema dir):
//   GSETTINGS_SCHEMA_DIR="$HOME/.local/share/gnome-shell/extensions/blur-my-shell@aunetx/schemas" \
//   P_RADIUS=26 P_BRIGHT=1.0 P_SHIFT=0.07 P_SAT=1.12 P_TINT=0 P_NOISE=0.03 \
//   gjs -m tools/set-popup-pipeline.js
//
// P_TINT adds a white veil (0 = off). P_DRY=1 only prints the parameters.
// BMS_EXT_DIR overrides the extension location.
import Gio from 'gi://Gio';
import GLib from 'gi://GLib';

const extDir = GLib.getenv('BMS_EXT_DIR')
    || `${GLib.get_home_dir()}/.local/share/gnome-shell/extensions/blur-my-shell@aunetx`;
const helperUrl = `file://${extDir}/settings/pipeline_settings.js`;

const { unpack_pipelines, pack_pipelines } = await import(helperUrl);

const id = 'pipeline_popup_glass';
const num = (k, d) => {
    const v = GLib.getenv(k);
    return v === null || v === '' ? d : Number.parseFloat(v);
};

const radius = num('P_RADIUS', 26);
const bright = num('P_BRIGHT', 1.0);
const shift = num('P_SHIFT', 0.07);
const sat = num('P_SAT', 1.12);
const tint = num('P_TINT', 0);
const noise = num('P_NOISE', 0.03);

const effects = [
    { type: 'dual_kawase_blur', id: 'effect_popup_glass_blur',
      params: { unscaled_radius: radius, brightness: bright } },
    { type: 'luminosity', id: 'effect_popup_glass_luminosity',
      params: { saturation_multiplicator: sat, brightness_shift: shift } },
];
if (tint > 0) {
    effects.push({ type: 'color', id: 'effect_popup_glass_tint',
        params: { color: [1, 1, 1, tint], blend_mode: 0 } });
}
effects.push({ type: 'noise', id: 'effect_popup_glass_noise',
    params: { noise, lightness: 0.5 } });

const summary = `r=${radius} b=${bright} shift=${shift} sat=${sat} tint=${tint} noise=${noise}`;
if (GLib.getenv('P_DRY') === '1') {
    print(`[set-popup] dry-run ${summary}`);
} else {
    const settings = Gio.Settings.new('org.gnome.shell.extensions.blur-my-shell');
    const pipelines = unpack_pipelines(settings.get_value('pipelines'));
    pipelines[id] = { name: 'Brighter Glass (popups)', effects };
    settings.set_value('pipelines', pack_pipelines(pipelines));
    Gio.Settings.sync();
    print(`[set-popup] ${summary}`);
}
