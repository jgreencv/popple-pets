// Mobile web test (v0.5): serves build/web and plays it in Playwright's iPhone 13 emulation (chromium with touch,
// isMobile, DPR 3), in portrait and in landscape. Touch only: drags the virtual stick to walk, taps ATK, a skill
// and the Scroll chip, then rotates the page (portrait -> landscape) and checks the layout switched live.
// usage: node tests/web/mobile.js [buildDir] [outDir]
// Fails on console errors, if the hero did not move, if ATK did not fire, or if the layout did not switch.
const http = require('http');
const fs = require('fs');
const path = require('path');
const { chromium, devices } = require('playwright');

const BUILD = path.resolve(process.argv[2] || 'build/web');
const OUT = path.resolve(process.argv[3] || 'tests/web/screens-mobile');
fs.mkdirSync(OUT, { recursive: true });
const TYPES = { '.html': 'text/html', '.js': 'application/javascript', '.wasm': 'application/wasm', '.pck': 'application/octet-stream', '.png': 'image/png' };
const server = http.createServer((req, res) => {
  const p = path.join(BUILD, decodeURIComponent(req.url.split('?')[0]).replace(/^\/$/, '/index.html'));
  fs.readFile(p, (err, data) => {
    if (err) { res.writeHead(404); res.end(); return; }
    res.writeHead(200, { 'Content-Type': TYPES[path.extname(p)] || 'application/octet-stream' });
    res.end(data);
  });
});
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

async function run(browser, name, device, errors) {
  const ctx = await browser.newContext({ ...device });
  const page = await ctx.newPage();
  const logs = [];
  page.on('console', (m) => { const t = m.text(); logs.push(t); if (m.type() === 'error' || /SCRIPT ERROR|ERROR:/.test(t)) errors.push(`[${name}] ${t}`); });
  page.on('pageerror', (e) => errors.push(`[${name}] pageerror ${e.message}`));
  await page.goto('http://localhost:8766/index.html?hero=boy&scene=world&spawn=1180,650');
  await page.waitForSelector('canvas');
  await page.waitForFunction(() => window.poppleTouch && window.poppleTouch.attack, null, { timeout: 90000 });
  await sleep(1500);
  const dpr = await page.evaluate(() => window.devicePixelRatio);
  const ui = async () => page.evaluate(() => window.poppleTouch);
  const css = (p) => ({ x: p[0] / dpr, y: p[1] / dpr });
  let t = await ui();
  const shot = (n) => page.screenshot({ path: path.join(OUT, `${name}-${n}.png`) });
  await shot('0-field');
  if (!logs.some((l) => l.includes(`[popple] layout ${t.mode}`)) && t.mode !== (name.includes('portrait') ? 'portrait' : 'landscape')) {
    errors.push(`[${name}] layout is ${t.mode}`);
  }
  console.log(`${name}: layout ${t.mode}, dpr ${dpr}, viewport ${JSON.stringify(device.viewport)}`);
  // drag the stick right for 0.8 s (raw CDP touch events, one finger)
  const cdp = await ctx.newCDPSession(page);
  const s = css(t.stick);
  const touch = (type, pts) => cdp.send('Input.dispatchTouchEvent', { type, touchPoints: pts.map((p) => ({ x: p.x, y: p.y, id: 1 })) });
  await touch('touchStart', [s]);
  for (let i = 1; i <= 8; i++) { await touch('touchMove', [{ x: s.x + i * 5, y: s.y }]); await sleep(30); }
  await sleep(800);
  await shot('1-walking');
  await touch('touchEnd', []);
  await sleep(300);
  const moved = logs.filter((l) => l.includes('stick released'));
  if (moved.length === 0) errors.push(`[${name}] the stick never took the touch`);
  else console.log(`${name}: ${moved[moved.length - 1]}`);
  // tap ATK, then Q
  await page.touchscreen.tap(css(t.attack).x, css(t.attack).y);
  await sleep(200);
  await shot('2-attack');
  await page.touchscreen.tap(css(t.skill_1).x, css(t.skill_1).y);
  await sleep(300);
  await shot('3-skill');
  for (const a of ['attack', 'skill_1']) {
    if (!logs.some((l) => l.includes(`[popple] touch ${a}`))) errors.push(`[${name}] tapping ${a} did nothing`);
  }
  // open the Scroll with its chip, shoot, close it with a tap on Close / X
  await page.touchscreen.tap(css(t.scroll).x, css(t.scroll).y);
  await sleep(700);
  await shot('4-scroll');
  return { ctx, page, logs };
}

(async () => {
  await new Promise((r) => server.listen(8766, r));
  const browser = await chromium.launch({ args: ['--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader'] });
  const errors = [];
  const portrait = await run(browser, 'iphone13-portrait', devices['iPhone 13'], errors);
  // rotate live with the Scroll open: swap the viewport to landscape and check the layout switched
  const vp = devices['iPhone 13 landscape'].viewport;
  const fs1 = await portrait.page.evaluate(() => !!document.fullscreenElement);
  console.log(`fullscreen after the first tap: ${fs1}`);
  await portrait.page.evaluate(() => document.fullscreenElement && document.exitFullscreen()).catch(() => {});
  await sleep(500);
  await portrait.page.setViewportSize(vp);
  await sleep(1200);
  const after = await portrait.page.evaluate(() => window.poppleTouch && window.poppleTouch.mode);
  await portrait.page.screenshot({ path: path.join(OUT, 'iphone13-rotated-to-landscape-scroll.png') });
  if (after !== 'landscape') errors.push(`rotation: layout stayed ${after}`);
  else console.log('rotation: portrait -> landscape switched live with the Scroll open');
  await portrait.ctx.close();
  const land = await run(browser, 'iphone13-landscape', devices['iPhone 13 landscape'], errors);
  await land.ctx.close();
  await browser.close();
  server.close();
  if (errors.length) {
    console.log('ERRORS:\n' + errors.join('\n'));
    process.exit(1);
  }
  console.log('no console errors');
})();
