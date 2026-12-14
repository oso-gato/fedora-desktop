// Node-only test of the Apache Guacamole 1.6 extension.
const assert = require('node:assert/strict');
const path = require('node:path');
const vm = require('node:vm');
const fs = require('node:fs');
let now = 0;
let timer, query, display = [1280, 720];
const sizes = [];
class Client {
    connect(data) { query = new URLSearchParams(data); }
    sendSize(w, h) { sizes.push([w, h]); }
    getDisplay() { return {getWidth: () => display[0], getHeight: () => display[1]}; }
    disconnect() {}
}
const Guacamole = {Client};
const window = {devicePixelRatio: 2};
vm.runInNewContext(fs.readFileSync(path.join(__dirname, '../native/viewport/viewport.js'), 'utf8'), {
    Guacamole, window, URLSearchParams, performance: {now: () => now},
    setTimeout(fn, delay) { timer = {fn, delay}; return timer; },
    clearTimeout(handle) { if (handle === timer) timer = undefined; }
});
function tick() {
    const next = timer;
    timer = undefined;
    next.fn();
}
const client = new Guacamole.Client();
client.connect('token=one%2Btwo&GUAC_WIDTH=2752&GUAC_HEIGHT=2064&GUAC_DPI=192');
assert.deepEqual([...query.values()], ['one+two', '1376', '1032', '96']);
tick();
assert.deepEqual(sizes.pop(), [1376, 1032]);
display = [1376, 1032];
tick();
assert.equal(timer, undefined);

for (const [w, h] of [[1024, 724], [1470, 956], [1512, 982], [1920, 1080]]) {
    client.sendSize(w * 2 - 8, h * 2 - 8);
    client.sendSize(w * 2, h * 2);
    assert.equal(timer.delay, 140);
    tick();
    assert.deepEqual(sizes.pop(), [w, h]);
}
client.sendSize(5120, 2880);
tick();
assert.deepEqual(sizes.pop(), [1920, 1080]);
window.devicePixelRatio = 1;
client.sendSize(1301, 881);
tick();
assert.deepEqual(sizes.pop(), [1300, 880]);
display = [1300, 880];
tick();
client.sendSize(1, 2);
assert.equal(timer, undefined);
for (const [width, height, w, h] of [[390, 844, 390, 844], [1032, 1376, 1032, 1376],
        [1440, 2560, 1080, 1920], [274, 822, 320, 960], [1200, 115, 1920, 240]]) {
    client.sendSize(width, height);
    tick();
    assert.deepEqual(sizes.pop(), [w, h]);
}
for (let i = 0; i <= 30; i++) {
    now = i * 25;
    client.sendSize(1280 + i, 740 + i);
}
assert.equal(timer.delay, 0);
tick();
assert.deepEqual(sizes.pop(), [1310, 770]);
client.sendSize(850, 676);
assert.equal(timer.delay, 140);
client.sendSize(1, 1);
tick();
assert.deepEqual(sizes.pop(), [850, 676]);
for (let i = 0; i < 3; i++) tick();
assert.equal(timer, undefined);
assert.deepEqual(sizes.splice(0), [[850, 676], [850, 676], [850, 676]]);
client.connect('GUAC_WIDTH=NaN&GUAC_HEIGHT=-2&token=ok');
assert.deepEqual([...query.values()], ['1280', '720', 'ok', '96']);
client.sendSize(800, 600);
client.disconnect();
assert.equal(timer, undefined);
assert.equal(sizes.length, 0);
console.log('PASS handshake, 2x density, long drags, rotation, cap, retries and disconnect');
