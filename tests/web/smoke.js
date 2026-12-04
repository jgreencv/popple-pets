// Web smoke test (v0.2): serves build/web, drives the game with Playwright (chromium), saves screenshots.
// usage: node tests/web/smoke.js [buildDir] [outDir]
// Flow: title -> New Game -> intro (skip) -> hero pick -> field skills Q/E/F -> attack north + south -> walk into the
// dojo gate -> entrance (skip) -> pick 6 -> battle with the new UI (one manual action, then auto) -> victory card ->
// back in the world -> Esc menu Save -> reload the page -> title Continue -> back in the world. Fails on console errors.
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
  const logs = [];
  const ctx = await browser.newContext({ viewport: { width: 960, height: 540 }, deviceScaleFactor: 1 });
  let page;
  let step = 0;
  const shot = async (name) => { await page.screenshot({ path: path.join(OUT, `${String(step++).padStart(2, '0')}-${name}.png`) }); };
  async function open(query) {
    page = await ctx.newPage();
    page.on('console', (m) => { const t = m.text(); logs.push(t); if (m.type() === 'error' || /SCRIPT ERROR|ERROR:/.test(t)) errors.push(`[${query}] ${t}`); });
    page.on('pageerror', (e) => errors.push(`[${query}] pageerror ${e.message}`));
    await page.goto(`http://localhost:8765/index.html${query}`);
    await page.waitForSelector('canvas');
    await page.waitForFunction(() => !document.querySelector('#status') || getComputedStyle(document.querySelector('#status')).display === 'none' || document.querySelector('#status').style.visibility === 'hidden', null, { timeout: 90000 }).catch(() => {});
    await sleep(2500);
    await page.mouse.move(480, 2);
  }
  async function hold(key, ms) { await page.keyboard.down(key); await sleep(ms); await page.keyboard.up(key); }
  async function press(key, wait = 150) { await page.keyboard.press(key); await sleep(wait); }

  // 1. title -> New Game (fresh browser context: no save yet, so New Game is the only entry)
  await open('?spawn=470,950');
  await shot('title');
  await press('Space', 1800);
  await shot('intro');
  await press('KeyX', 900);  // any key skips the text
  await shot('intro-pick');
  await press('Space', 2500);  // the boy (Swordsman)
  await shot('world');

  // 2. field skills Q / E / F, then attacks north and south
  await press('KeyQ', 200);
  await shot('skill-q-rising-cut');
  await sleep(400);
  await press('KeyE', 200);
  await shot('skill-e-tide-guard');
  await sleep(700);
  await press('KeyF', 300);
  await shot('skill-f-banner-shout');
  await sleep(400);
  await hold('KeyW', 90); await press('KeyJ', 140);
  await shot('attack-north');
  await sleep(300);
  await hold('KeyS', 90); await press('KeyJ', 140);
  await shot('attack-south');
  await sleep(300);

  // 3. walk into the dojo gate -> entrance -> pick -> battle
  for (let k = 0; k < 12 && !logs.some((t) => t.includes('[popple] scene dojo_entrance')); k++) await hold('KeyW', 400);
  if (!logs.some((t) => t.includes('[popple] scene dojo_entrance'))) errors.push('never reached the dojo entrance');
  await sleep(2600);
  await shot('entrance');
  await press('KeyX', 600);  // skip the dialogue
  await shot('pick');
  await press('Enter', 2600);
  await shot('battle-start');
  // one manual action: wait for the action strip, then use the strip (Attack if anything is in range, else Wait)
  await sleep(2500);
  await press('Digit1', 400);
  await shot('battle-action');
  await press('Escape', 200);
  await page.keyboard.press('F2');  // auto battle for the rest
  let i = 0;
  for (; i < 60; i++) {
    await sleep(2000);
    if (i === 3) await shot('battle-mid');
    if (logs.some((t) => t.includes('[popple] battle_end'))) break;
  }
  await sleep(1500);
  await shot('victory-card');
  await press('Space', 2500);  // leave the card -> world (autosave)
  await shot('back-in-world');

  // 4. explicit save from the Esc menu (row 2: Save game)
  await press('Escape', 500);
  await press('KeyS', 150);
  await press('Space', 600);
  await shot('pause-saved');
  await press('Escape', 400);

  // 5. reload -> title shows Continue -> back in the world
  await page.close();
  await open('');
  await shot('title-continue');
  await press('Space', 3000);
  await shot('continued');
  const cont = logs.some((t) => t.includes('[popple] loaded'));
  if (!cont) errors.push('continue did not load the save (no "[popple] loaded" log)');
  if (!logs.some((t) => t.includes('[popple] battle_end'))) errors.push('battle did not finish (no "[popple] battle_end" log)');

  await browser.close();
  server.close();
  console.log(errors.length ? 'ERRORS:\n' + errors.join('\n') : 'no console errors');
  process.exit(errors.length ? 1 : 0);
})().catch((e) => { console.error(e); server.close(); process.exit(2); });
