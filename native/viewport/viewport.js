// Guacamole 1.6.0 sends physical pixels on both initial connect and resize.
// Request logical pixels so a 2x screen doesn't quadruple the server workload.
(() => {
    const fit = (width, height) => {
        const ratio = window.devicePixelRatio || 1;
        const scale = Math.min(1 / ratio, 1920 / width, 1080 / height);
        return [Math.max(2, 2 * Math.floor(width * scale / 2)),
                Math.max(2, 2 * Math.floor(height * scale / 2))];
    };

    Guacamole.Client = new Proxy(Guacamole.Client, {
        construct(target, args) {
            const client = Reflect.construct(target, args);
            const connect = client.connect.bind(client);
            const send = client.sendSize.bind(client);
            const disconnect = client.disconnect.bind(client);
            let timer;
            // Some RDP servers advertise the previous session size before
            // the display-control channel opens. Retry only while mismatched.
            const request = (w, h, delay, retries) => {
                clearTimeout(timer);
                timer = setTimeout(() => {
                    const display = client.getDisplay();
                    if (display.getWidth() === w && display.getHeight() === h) return;
                    send(w, h);
                    if (retries) request(w, h, 950, retries - 1);
                }, delay);
            };
            client.connect = data => {
                const params = new URLSearchParams(data);
                if (!params.has('GUAC_WIDTH') || !params.has('GUAC_HEIGHT')) return connect(data);
                const [w, h] = fit(+params.get('GUAC_WIDTH'), +params.get('GUAC_HEIGHT'));
                params.set('GUAC_WIDTH', w);
                params.set('GUAC_HEIGHT', h);
                params.set('GUAC_DPI', 96);
                const result = connect(params.toString());
                request(w, h, 750, 3);
                return result;
            };
            client.sendSize = (width, height) => {
                clearTimeout(timer);
                // Ignore transient tiny viewports while minimizing or rotating.
                const [w, h] = fit(width, height);
                if (w < 480 || h < 320) return;
                request(w, h, 250, 3);
            };
            client.disconnect = () => {
                clearTimeout(timer);
                return disconnect();
            };
            return client;
        }
    });
})();
