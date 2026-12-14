// Guacamole 1.6 reports device pixels. Use the visible logical size for both
// the initial handshake and display-control updates on a high-density device.
(() => {
    const fit = (width, height) => {
        const ratio = window.devicePixelRatio || 1;
        if (!(Number.isFinite(width) && Number.isFinite(height) &&
              Number.isFinite(ratio) && ratio > 0)) return null;
        if (width / ratio < 100 || height / ratio < 100) return null;
        // Retain the same CPU budget when rotating a tablet. Very narrow
        // windows use local fit at the server's minimum usable geometry.
        const [maxW, maxH] = width >= height ? [1920, 1080] : [1080, 1920];
        const scale = Math.min(maxW / width, maxH / height,
            Math.max(1 / ratio, 320 / width, 240 / height));
        return [Math.max(320, 2 * Math.floor(width * scale / 2 + 1e-8)),
                Math.max(240, 2 * Math.floor(height * scale / 2 + 1e-8))];
    };

    Guacamole.Client = new Proxy(Guacamole.Client, {
        construct(target, args) {
            const client = Reflect.construct(target, args);
            const connect = client.connect.bind(client);
            const send = client.sendSize.bind(client);
            const disconnect = client.disconnect.bind(client);
            let timer, dragStart;
            // Retry the latest target if the RDP display-control channel
            // arrived late. Never replay a stale size after a newer resize.
            const request = (w, h, delay, retries) => {
                clearTimeout(timer);
                timer = setTimeout(() => {
                    dragStart = undefined;
                    const display = client.getDisplay();
                    if (display.getWidth() === w && display.getHeight() === h) return;
                    send(w, h);
                    if (retries) request(w, h, 950, retries - 1);
                }, delay);
            };
            client.connect = data => {
                const params = new URLSearchParams(data);
                if (!params.has('GUAC_WIDTH') || !params.has('GUAC_HEIGHT')) return connect(data);
                const [w, h] = fit(+params.get('GUAC_WIDTH'), +params.get('GUAC_HEIGHT')) || [1280, 720];
                params.set('GUAC_WIDTH', w);
                params.set('GUAC_HEIGHT', h);
                params.set('GUAC_DPI', 96);
                const result = connect(params.toString());
                request(w, h, 750, 3);
                return result;
            };
            client.sendSize = (width, height) => {
                const target = fit(width, height);
                if (!target) return;
                // Reflow during long drags too. A stream of 60 Hz events
                // must not postpone the remote resize indefinitely.
                const now = performance.now();
                if (dragStart === undefined) dragStart = now;
                request(...target, Math.max(0, Math.min(140, dragStart + 750 - now)), 3);
            };
            client.disconnect = () => {
                clearTimeout(timer);
                dragStart = undefined;
                return disconnect();
            };
            return client;
        }
    });
})();
