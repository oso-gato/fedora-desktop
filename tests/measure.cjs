// One already-running, disposable pod. Takes control and opens a terminal.
// Read only the test password on stdin. Time the Guacamole display, not the DOM viewport.
const {chromium} = require('playwright');
const {execFileSync} = require('node:child_process');
const fs = require('node:fs');
const path = require('node:path');
const assert = require('node:assert/strict');
const {performance} = require('node:perf_hooks');

const sequence = [[390,844],[844,390],[1376,1032],[1032,1376],[1470,956],
                  [1512,982],[1920,1080],[1301,881],[1024,724]];

function monitor() {
    const get = key => JSON.parse(execFileSync('podman',
        ['exec', 'fedora-desktop', 'hyprctl', '-i', '0', '-j', key], {encoding:'utf8'}));
    const outputs = get('monitors');
    assert.equal(outputs.length, 1);
    return [outputs[0].width, outputs[0].height,
        get('clients').filter(c => c.class === 'foot').map(c => c.pid)];
}

function startMarker() {
    // Start a known program in a new terminal without typing shell commands
    // into whichever window happened to have focus on connection.
    const source = fs.readFileSync(path.join(__dirname, 'marker.py'), 'utf8');
    execFileSync('podman', ['exec', '-d', 'fedora-desktop', 'bash', '-ec',
        'export WAYLAND_DISPLAY=$(hyprctl -j instances | jq -er ".[0].wl_socket"); ' +
        'exec foot --fullscreen python -c "$1"', 'marker', source]);
}

async function color(page, channel) {
    const handle = await page.waitForFunction(i => {
        const d = window.measuredDisplay;
        const c = d.getDefaultLayer().getCanvas().getContext('2d');
        const p = c.getImageData(d.getWidth() >> 1, d.getHeight() >> 1, 1, 1).data;
        return p[i] > 180 && p[(i+1)%3] < 90 && p[(i+2)%3] < 90;
    }, channel, {timeout: 5000, polling: 9});
    await handle.dispose();
}

async function measure(url, password, observe = monitor, marker = null) {
    const sizes = marker ? [[1376,1032], ...sequence.filter(([w]) => w !== 1376)] : sequence;
    const [initialW, initialH] = marker ? sizes[0] : [1024,724];
    const browser = await chromium.launch({
        executablePath: process.env.CHROMIUM, args: ['--disable-gpu']
    });
    try {
        const page = await browser.newPage({
            viewport: {width: initialW, height: initialH}, deviceScaleFactor: 2, hasTouch: true
        });
        let tunnels = 0;
        page.on('websocket', ws => {
            if (ws.url().includes('/websocket-tunnel')) tunnels++;
        });
        await page.goto(url);
        await page.locator('input[name=username]').fill('omarchy');
        await page.locator('input[name=password]').fill(password);
        await page.evaluate(() => {
            // Observe the real client after the extension has installed its resize policy.
            Guacamole.Client = new Proxy(Guacamole.Client, {
                construct(target, args) {
                    const client = Reflect.construct(target, args);
                    window.measuredDisplay = client.getDisplay();
                    return client;
                }
            });
        });
        const [socket] = await Promise.all([
            page.waitForEvent('websocket', {
                predicate: ws => ws.url().includes('/websocket-tunnel'), timeout: 15000
            }), page.keyboard.press('Enter')
        ]);
        const wait = (w,h) => page.waitForFunction(([width,height]) => {
            const d = window.measuredDisplay;
            return d && d.getWidth() === width && d.getHeight() === height;
        }, [w,h], {timeout:10000});
        await wait(initialW,initialH);
        await page.waitForTimeout(1000);
        const previous = observe()[2];
        if (marker) await marker(page);
        else await page.keyboard.press('Alt+Enter');
        await page.waitForTimeout(1800);
        const pid = observe()[2].find(p => !previous.includes(p));
        assert.ok(pid, 'No new Foot window');
        if (marker) await color(page, 2);
        console.log(marker ? 'width,height,key1_ms,key2_ms,key3_ms,key4_ms,key5_ms,key6_ms,key7_ms,key8_ms'
            : 'step,width,height,display_ms');
        for (const [i, [width,height]] of sizes.entries()) {
            const w = width & ~1, h = height & ~1;
            const start = performance.now();
            await page.setViewportSize({width,height});
            await wait(w,h);
            const elapsed = Math.round(performance.now() - start);
            // Exclude inspection time. Reject a scaled canvas and a replaced terminal.
            await page.waitForTimeout(marker ? 550 : 500);
            const [actualW,actualH,pids] = observe();
            assert.deepEqual([actualW,actualH], [w,h]);
            assert.ok(pids.includes(pid));
            if (marker) {
                const delays = [];
                for (let k = 0; k < 8; k++) {
                    const sent = performance.now();
                    await page.keyboard.press(k % 2 ? 'g' : 'r');
                    await color(page, k % 2);
                    delays.push(Math.round(performance.now() - sent));
                    await page.waitForTimeout(85);
                }
                console.log([w,h,...delays].join(','));
            } else console.log([i + 1,w,h,elapsed].join(','));
            assert.equal(tunnels, 1);
            assert.equal(socket.isClosed(), false);
        }
        if (marker) await page.keyboard.press('x');
    } finally {
        await browser.close();
    }
}

if (require.main === module) {
    measure('http://127.0.0.1:8080/guacamole/', fs.readFileSync(0,'utf8').trim(),
            monitor, process.argv.includes('--keys') ? startMarker : null)
        .catch(error => { console.error(error.message); process.exitCode = 1; });
}
module.exports = measure;
