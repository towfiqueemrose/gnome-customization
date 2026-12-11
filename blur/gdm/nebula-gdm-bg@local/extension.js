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
