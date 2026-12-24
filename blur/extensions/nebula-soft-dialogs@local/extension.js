import Clutter from 'gi://Clutter';
import * as Lightbox from 'resource:///org/gnome/shell/ui/lightbox.js';
import {Extension} from 'resource:///org/gnome/shell/extensions/extension.js';

// GNOME Shell 51 dims modal dialogs (Power Off, Log Out, ...) with a radial
// vignette: brightness 0.5 / sharpness 0.7. That leaves only 50% of the
// wallpaper visible in the centre and 15% in the corners, which makes the
// background behind the dialog almost black. Keep a gentle dim that still
// separates the dialog from the wallpaper, but without crushing the image.
//
// The radial shader's remaining brightness is:
//   pixel_brightness * brightness   where
//   pixel_brightness = 1 - sharpness * t (t = 0 centre, 1 corner)
// So brightness 0.78 / sharpness 0.35 keeps ~78% in the centre and ~51% in
// the corners (versus 50% / 15% stock).
const BRIGHTNESS = 0.78;
const SHARPNESS = 0.35;

export default class NebulaSoftDialogsExtension extends Extension {
    enable() {
        this._originalLightOn = Lightbox.Lightbox.prototype.lightOn;

        const brightness = BRIGHTNESS;
        const sharpness = SHARPNESS;
        Lightbox.Lightbox.prototype.lightOn = function (fadeInTime) {
            this.remove_all_transitions();

            const easeProps = {
                duration: fadeInTime || 0,
                mode: Clutter.AnimationMode.EASE_OUT_QUAD,
            };

            const onComplete = () => {
                this._active = true;
                this.notify('active');
            };

            this.show();

            if (this._radialEffect) {
                this.ease_property('@effects.radial.brightness',
                    brightness, easeProps);
                this.ease_property('@effects.radial.sharpness',
                    sharpness, {onComplete, ...easeProps});
            } else {
                this.ease({
                    ...easeProps,
                    opacity: 255 * this._fadeFactor,
                    onComplete,
                });
            }
        };

        log(`[nebula-soft-dialogs] enabled brightness=${brightness} sharpness=${sharpness}`);
    }

    disable() {
        if (this._originalLightOn) {
            Lightbox.Lightbox.prototype.lightOn = this._originalLightOn;
            this._originalLightOn = null;
        }
        log('[nebula-soft-dialogs] disabled');
    }
}
