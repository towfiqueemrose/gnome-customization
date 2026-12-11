// Take a screenshot through the XDG desktop portal.
//
// Usage:  gjs -m tools/portal-screenshot.js
//
// The portal saves the file itself (usually ~/Pictures/Screenshot-N.png) and
// the filename is printed as the RESULT line. This avoids the AccessDenied
// errors that org.gnome.Shell.Screenshot gives on modern GNOME.
import Gio from 'gi://Gio';
import GLib from 'gi://GLib';

const token = 'opencode_check_' + Date.now();
const bus = Gio.DBus.session;
const sender = bus.get_unique_name().replace(/^:/, '').replace(/\./g, '_');
const requestPath = `/org/freedesktop/portal/desktop/request/${sender}/${token}`;

const loop = GLib.MainLoop.new(null, false);
const sub = bus.signal_subscribe(
    'org.freedesktop.portal.Desktop',
    'org.freedesktop.portal.Request',
    'Response',
    requestPath,
    null,
    Gio.DBusSignalFlags.NONE,
    (conn, senderName, objectPath, iface, signal, params) => {
        const [response, results] = params.deepUnpack();
        print(`RESPONSE=${response}`);
        print(`URI=${results?.uri ?? null}`);
        loop.quit();
    }
);

const callParams = new GLib.Variant('(sa{sv})', [
    '',
    {
        handle_token: new GLib.Variant('s', token),
        interactive: new GLib.Variant('b', false),
    },
]);

bus.call(
    'org.freedesktop.portal.Desktop',
    '/org/freedesktop/portal/desktop',
    'org.freedesktop.portal.Screenshot',
    'Screenshot',
    callParams,
    null,
    Gio.DBusCallFlags.NONE,
    10000,
    null,
    (conn, res) => {
        try {
            const reply = bus.call_finish(res);
            print(`HANDLE=${reply.deepUnpack()[0]}`);
        } catch (e) {
            print(`ERROR=${e.message}`);
            loop.quit();
        }
    }
);

GLib.timeout_add_seconds(GLib.PRIORITY_DEFAULT, 15, () => {
    print('TIMEOUT');
    loop.quit();
    return GLib.SOURCE_REMOVE;
});

loop.run();
bus.signal_unsubscribe(sub);
