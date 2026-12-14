// Run on the pod host with the web password on stdin. This takes control.
const assert = require('node:assert/strict');
const {execFileSync} = require('node:child_process');
const fs = require('node:fs');
const {chromium} = require('playwright');

function monitor() {
    const json = execFileSync('podman', ['exec', 'fedora-desktop',
        'hyprctl', '-i', '0', '-j', 'monitors'], {encoding: 'utf8'});
    const outputs = JSON.parse(json);
    assert.equal(outputs.length, 1);
    assert.equal(outputs[0].name, 'hypr-rdp-1');
    return outputs[0];
}

async function test(url, password, readMonitor, density = 2) {
    const browser = await chromium.launch({
        executablePath: process.env.CHROMIUM, args: ['--disable-gpu']
    });
    try {
        const page = await browser.newPage({
            viewport: {width: 1024, height: 724}, deviceScaleFactor: density, hasTouch: true
        });
        let tunnels = 0;
        page.on('websocket', ws => {
            if (ws.url().includes('/websocket-tunnel')) tunnels++;
        });
        await page.goto(url);
        await page.locator('input[name=username]').fill('omarchy');
        await page.locator('input[name=password]').fill(password);
        const [socket] = await Promise.all([
            page.waitForEvent('websocket', {
                predicate: ws => ws.url().includes('/websocket-tunnel'), timeout: 15000
            }),
            page.keyboard.press('Enter')
        ]);
        async function verify(width, height, w = width, h = height) {
            const deadline = Date.now() + 8000;
            let matches = 0;
            while (Date.now() < deadline && matches < 3) {
                await page.waitForTimeout(350);
                const current = readMonitor();
                matches = current.width === w && current.height === h ? matches + 1 : 0;
            }
            assert.equal(matches, 3, 'Unstable or wrong output at ' + width + 'x' + height);
            assert.equal(tunnels, 1);
            assert.equal(socket.isClosed(), false);
            console.log('PASS', width, height, '=>', w, h);
        }
        for (const [width, height, w, h] of [
            [1024,724], [360,784], [390,844], [844,390],
            // Exercise a range of wider, nearly square unfolded viewports.
            [640,512], [768,600], [844,680], [960,768], [390,844],
            [1366,1024], [1024,1366], [1376,1032], [1032,1376],
            [1470,956], [1512,982], [1920,1080],
            [2400,1350,1920,1080], [1301,881,1300,880], [1024,724]
        ]) {
            await page.setViewportSize({width, height});
            await verify(width, height, w, h);
        }
        // Exercise intermediate odd dimensions and rapid reversals during a drag.
        for (const stops of [
            [[1543,973]], [[1031,747]], [[1814,1034]],
            [[1491,817],[1604,901],[1298,858]], [[1470,956]], [[1472,956]],
            [[934,613],[1919,1079],[1024,724]], [[1280,720]],
            // Repeatable random sample from the native RDP cross-client run.
            [[1038,872]], [[1550,634]], [[927,804]], [[1187,643]],
            [[1463,622]], [[901,680]], [[1083,594]], [[1683,748]],
            [[985,734]], [[1066,751]], [[912,623]], [[1292,764]],
            [[1075,881]], [[1777,780]], [[1230,860]], [[960,871]]
        ]) {
            for (const [w, h] of stops) {
                const from = page.viewportSize();
                for (let i = 1; i <= 24; i++) {
                    await page.setViewportSize({
                        width: Math.round(from.width + i * (w - from.width) / 24),
                        height: Math.round(from.height + i * (h - from.height) / 24)
                    });
                    await page.waitForTimeout(30);
                }
            }
            const {width, height} = page.viewportSize();
            await verify(width, height, width & ~1, height & ~1);
        }
    } finally {
        await browser.close();
    }
}

if (require.main === module) {
    test('http://127.0.0.1:8080/guacamole/', fs.readFileSync(0, 'utf8').trim(),
         monitor, process.argv.includes('--3x') ? 3 : 2)
        .catch(error => { console.error(error.message); process.exitCode = 1; });
}
module.exports = test;
