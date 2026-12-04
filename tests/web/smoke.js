// Web smoke test: serves build/web, drives the game with Playwright (chromium), saves screenshots.
// usage: node tests/web/smoke.js [buildDir] [outDir]
// Uses the no-threads web export, so no COOP/COEP headers are needed (they are still sent, harmlessly).
const http = require('http');
const fs = require('fs');
const path = require('path');
const { chromium } = require('playwright');

const BUILD = path.resolve(process.argv[2] || 'build/web');
const OUT = path.resolve(process.argv[3] || 'tests/web/screens');
fs.mkdirSync(OUT, { recursive: true });
const TYPES = { '.html': 'text/html', '.js': 'application/javascript', '.wasm': 'application/wasm', '.pck': 'application/octet-stream', '.png': 'image/png' };

const server = http.createServer((req, res) => {
  const p = path.join(BUILD, decodeURIComponent(req.url.split('?')[0]).replace(/^\/$/, '/index.html'));
  fs.readFile(p, (err, data) => {
    if (err) { res.writeHead(404); res.end(); return; }
    res.writeHead(200, { 'Content-Type': TYPES[path.extname(p)] || 'application/octet-stream',
      'Cross-Origin-Opener-Policy': 'same-origin', 'Cross-Origin-Embedder-Policy': 'require-corp' });
    res.end(data);
  });
});

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

(async () => {
  await new Promise((r) => server.listen(8765, r));
  const browser = await chromium.launch({ args: ['--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader'] });
  const errors = [];
  async function open(query) {
    const ctx = await browser.newContext({ viewport: { width: 960, height: 540 }, deviceScaleFactor: 1 });
    const page = await ctx.newPage();
    page.on('console', (m) => { const t = m.text(); if (m.type() === 'error' || /SCRIPT ERROR|ERROR:/.test(t)) errors.push(`[${query}] ${t}`); });
    page.on('pageerror', (e) => errors.push(`[${query}] pageerror ${e.message}`));
    await page.goto(`http://localhost:8765/index.html${query}`);
    await page.waitForSelector('canvas');
    await page.waitForFunction(() => !document.querySelector('#status') || getComputedStyle(document.querySelector('#status')).display === 'none' || document.querySelector('#status').style.visibility === 'hidden', null, { timeout: 90000 }).catch(() => {});
    await sleep(2500);
    await page.mouse.click(480, 20);
    return { ctx, page };
  }
  async function hold(page, key, ms) { await page.keyboard.down(key); await sleep(ms); await page.keyboard.up(key); }

  // 1. title
  let { ctx, page } = await open('');
  await page.screenshot({ path: path.join(OUT, '0-title.png') });
  await ctx.close();

  // 2. world: girl casts an orb with the party following
  ({ ctx, page } = await open('?hero=girl&scene=world&spawn=1120,650'));
  await sleep(1500);
  await hold(page, 'KeyD', 700);
  await page.keyboard.press('Space');
  await sleep(520);
  await page.screenshot({ path: path.join(OUT, '1-world-girl-orb-party.png') });
  // 3. pets attack the wild Popple (F)
  await page.keyboard.press('KeyF');
  await sleep(750);
  await page.screenshot({ path: path.join(OUT, '2-pets-attack-wild.png') });
  await sleep(600);
  await page.keyboard.press('KeyF');
  await sleep(700);
  await page.screenshot({ path: path.join(OUT, '2b-pets-attack-wild.png') });
  // dodge + run
  await page.keyboard.down('ShiftLeft'); await hold(page, 'KeyA', 500); await page.keyboard.up('ShiftLeft');
  await page.keyboard.press('KeyC');
  await sleep(120);
  await page.screenshot({ path: path.join(OUT, '3-dodge.png') });
  // the docks (spawn view)
  await ctx.close();
  ({ ctx, page } = await open('?hero=boy&scene=world'));
  await sleep(1200);
  await hold(page, 'KeyD', 1200);
  await page.keyboard.press('Space');
  await sleep(250);
  await page.screenshot({ path: path.join(OUT, '4-docks-boy-slash.png') });
  await ctx.close();
  ({ ctx, page } = await open('?hero=girl&scene=world&spawn=930,336'));
  await sleep(1500);
  await hold(page, 'KeyD', 1500);
  await page.screenshot({ path: path.join(OUT, '4b-bridge.png') });
  await ctx.close();
  ({ ctx, page } = await open('?hero=boy&scene=world&spawn=1632,370'));
  await sleep(1200);
  await hold(page, 'KeyS', 2200);
  await page.screenshot({ path: path.join(OUT, '4c-pier.png') });
  await ctx.close();

  // 4. battle: one manual step (menu visible), then auto battle until it returns to the world
  ({ ctx, page } = await open('?hero=boy&scene=battle'));
  await sleep(2500);
  await page.screenshot({ path: path.join(OUT, '5-battle-start.png') });
  await page.keyboard.press('Enter'); // Move
  await sleep(300);
  await page.keyboard.press('ArrowRight');
  await page.keyboard.press('Enter');
  await sleep(1000);
  await page.screenshot({ path: path.join(OUT, '5b-battle-menu.png') });
  await page.keyboard.press('Tab'); // auto battle on
  for (let i = 0; i < 12; i++) {
    await sleep(2500);
    if (i === 2) await page.screenshot({ path: path.join(OUT, '6-battle-mid.png') });
  }
  await page.screenshot({ path: path.join(OUT, '7-battle-end-or-world.png') });
  await ctx.close();

  // 5. full loop: walk into the dojo gate -> battle (auto) -> back on the map by the gate
  ({ ctx, page } = await open('?hero=girl&scene=world&spawn=480,960&auto=1'));
  await sleep(1200);
  await hold(page, 'KeyW', 1400);
  await sleep(2500);
  await page.screenshot({ path: path.join(OUT, '8-gate-battle.png') });
  let back = false;
  for (let i = 0; i < 30 && !back; i++) { await sleep(2000); }
  await page.screenshot({ path: path.join(OUT, '9-back-at-gate.png') });
  await ctx.close();

  await browser.close();
  server.close();
  console.log(errors.length ? 'ERRORS:\n' + errors.join('\n') : 'no console errors');
  process.exit(errors.length ? 1 : 0);
})().catch((e) => { console.error(e); server.close(); process.exit(2); });
