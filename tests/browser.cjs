// Run against a private test session forwarded to loopback.
const { chromium } = require('playwright');
const { execFileSync } = require('node:child_process');
const assert = require('node:assert/strict');
const fs = require('node:fs');

(async () => {
  const password = fs.readFileSync(0, 'utf8').replace(/\r?\n$/, '');
  assert(password, 'Pass the web password on stdin');
  const port = Number(process.env.PORT || 3000);
  const url = 'http://127.0.0.1:' + port + '/';
  assert.equal((await fetch(url, {redirect: 'manual'})).status, 401);
  const browser = await chromium.launch({
    executablePath: process.env.CHROMIUM,
    args: ['--disable-gpu', '--autoplay-policy=no-user-gesture-required']
  });
  try {
    const page = await browser.newPage({
      viewport: {width: 1280, height: 720},
      httpCredentials: {username: 'desktop', password, origin: new URL(url).origin}
    });
    let connected = false;
    page.on('websocket', ws => ws.on('framereceived', () => { connected = true; }));
    const response = await page.goto(url, {waitUntil: 'domcontentloaded'});
    assert.equal(response.status(), 200);
    await page.waitForTimeout(7000);
    assert(connected, 'No WebSocket data');
    await page.screenshot({path: 'desktop.png'});
    await page.mouse.click(625, 360);
    await page.keyboard.press('Alt+Enter');
    await page.waitForTimeout(4000);
    // Only the remote shell can produce the expected string.
    await page.keyboard.type('omarchy-version; omarchy-hw-software-rendering --print; echo cpu-test-$((123*17))', {delay: 95});
    await page.keyboard.press('Enter');
    for (let i = 0; i < 6; i++) {
      await page.waitForTimeout(2000);
      await page.screenshot({path: 'terminal.png'});
      const text = execFileSync('tesseract', ['terminal.png', 'stdout', '--psm', '6'], {encoding: 'utf8'});
      if (/cpu-test-2091/i.test(text) && text.includes('4.6.1')) {
        console.log('PASS browser authentication, WebSocket frames, 4.6.1 and terminal input');
        return;
      }
    }
    throw new Error('Inspect terminal.png for missing output or OCR errors');
  } finally {
    await browser.close();
  }
})().catch(error => { console.error(error); process.exitCode = 1; });
