// Node-only test of the Apache Guacamole 1.6 extension.
const assert = require('node:assert/strict');
const path = require('node:path');
const vm = require('node:vm');
const fs = require('node:fs');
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
    Guacamole, window, URLSearchParams,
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
    assert.equal(timer.delay, 250);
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
client.sendSize(1, 2);
assert.equal(timer, undefined);
client.sendSize(800, 600);
client.disconnect();
assert.equal(timer, undefined);
assert.equal(sizes.length, 0);
console.log('PASS handshake, 2x density, coalescing, cap, retries and disconnect');
