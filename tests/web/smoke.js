// Web smoke test (v0.3): serves build/web, drives the game with Playwright (chromium), saves screenshots.
// usage: node tests/web/smoke.js [buildDir] [outDir]
// Flow: title -> New Game -> intro (skip) -> boy -> race (Rillkin) -> class (Tinker) -> class skills Q/E/F -> gain
// Resonance (Popples + attacks on wilds) -> Scroll Gear tab -> H controls overlay -> Esc menu Save -> reload the
// page -> title Continue -> back in the world as the Rillkin Tinker. Fails on console errors.
// (The v0.2 dojo battle flow is covered by tests/shots/shots.gd "battle" and the ?scene=battle hook.)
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

  // 1. title -> New Game -> intro -> hero pick -> character creation (v0.3): Rillkin (row 3), then Tinker
  await open('?spawn=1180,650');
  await shot('title');
  await press('Space', 1800);
  await shot('intro');
  await press('KeyX', 900);  // any key skips the text
  await shot('intro-pick');
  await press('Space', 1200);  // the boy -> race list
  await press('KeyS', 200);
  await press('KeyS', 300);
  await shot('race-pick');
  await press('Space', 800);  // -> class list (the race's valid classes, strong first)
  await shot('path-pick');
  // v0.4b: the path screen comes first; the last row opens the branch classes (testing), which start on the
  // race's own class (Rillkin: Tinker)
  await press('KeyW', 300);
  await press('Space', 800);
  await shot('class-pick');
  await press('Space', 2500);  // Tinker -> world
  await shot('world');
  if (!logs.some((t) => t.includes('[popple] created boy rillkin tinker'))) errors.push('creation did not make a Rillkin Tinker');

  // 2. class skills Q / E / F (Tinker: Spring Trap, Plank Wall, Wind-up Helper)
  await press('KeyQ', 300);
  await shot('skill-q');
  await sleep(500);
  await press('KeyE', 300);
  await shot('skill-e');
  await sleep(500);
  await press('KeyF', 300);
  await shot('skill-f');
  await sleep(500);

  // 3. gain Resonance: send the Popples and swing at nearby wilds until a "[popple] resonance" log
  const dirs = ['KeyD', 'KeyA', 'KeyS', 'KeyW'];
  for (let k = 0; k < 24 && !logs.some((t) => t.includes('[popple] resonance')); k++) {
    await press('KeyL', 100);
    await hold(dirs[k % 4], 300);
    await press('KeyJ', 250);
    await press('KeyJ', 250);
  }
  if (!logs.some((t) => t.includes('[popple] resonance'))) errors.push('no Resonance gained (no "[popple] resonance" log)');
  await shot('resonance');

  // 4. the Scroll's Gear tab (Hero, Popples, Bond, Skills, Gear), then the H controls overlay
  await press('Tab', 500);
  await press('KeyD', 150); await press('KeyD', 150); await press('KeyD', 150); await press('KeyD', 400);
  await shot('gear-tab');
  await press('Escape', 400);
  await press('KeyH', 400);
  await shot('controls');
  if (!logs.some((t) => t.includes('[popple] controls overlay open'))) errors.push('H did not open the controls overlay');
  await press('KeyH', 400);

  // 5. explicit save from the Esc menu (row 2: Save game)
  await press('Escape', 500);
  await press('KeyS', 150);
  await press('Space', 600);
  await shot('pause-saved');
  await press('Escape', 400);

  // 6. reload -> title shows Continue -> back in the world as the same Rillkin Tinker
  await page.close();
  await open('');
  await shot('title-continue');
  await press('Space', 3000);
  await shot('continued');
  if (!logs.some((t) => t.includes('[popple] loaded save: boy rillkin tinker'))) errors.push('continue did not load the Rillkin Tinker save');

  await browser.close();
  server.close();
  console.log(errors.length ? 'ERRORS:\n' + errors.join('\n') : 'no console errors');
  process.exit(errors.length ? 1 : 0);
})().catch((e) => { console.error(e); server.close(); process.exit(2); });
