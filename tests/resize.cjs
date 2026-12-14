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

async function test(url, password, readMonitor) {
    const browser = await chromium.launch({
        executablePath: process.env.CHROMIUM, args: ['--disable-gpu']
    });
    try {
        const page = await browser.newPage({
            viewport: {width: 1024, height: 724}, deviceScaleFactor: 2, hasTouch: true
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
        for (const [width, height, w = width, h = height] of [
            [1024,724], [1376,1032], [1470,956], [1512,982], [1920,1080],
            [2400,1350,1920,1080], [1301,881,1300,880], [1024,724]
        ]) {
            await page.setViewportSize({width, height});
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
    } finally {
        await browser.close();
    }
}

if (require.main === module) {
    test('http://127.0.0.1:8080/guacamole/', fs.readFileSync(0, 'utf8').trim(), monitor)
        .catch(error => { console.error(error.message); process.exitCode = 1; });
}
module.exports = test;
