// Web music test (v0.6): browsers block audio until the first tap or key. Checks that the game asks for the title
// track without starting or erroring before any input, starts it on the first key, and that sound then really
// reaches the page's audio output (an analyser tapped in front of the speakers). Fails on console errors.
// usage: node tests/web/music.js [buildDir]
const http = require('http');
const fs = require('fs');
const path = require('path');
const { chromium } = require('playwright');

const BUILD = path.resolve(process.argv[2] || 'build/web');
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

(async () => {
  await new Promise((r) => server.listen(8766, r));
  // the autoplay policy is left ON (no --autoplay-policy flag), as on a real phone
  const browser = await chromium.launch({ args: ['--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader'] });
  const page = await (await browser.newContext({ viewport: { width: 960, height: 540 } })).newPage();
  const logs = [];
  const errors = [];
  page.on('console', (m) => { const t = m.text(); logs.push(t); if (m.type() === 'error' || /SCRIPT ERROR|ERROR:/.test(t)) errors.push(t); });
  page.on('pageerror', (e) => errors.push('pageerror ' + e.message));
  // count AudioContexts and their state from inside the page
  await page.addInitScript(() => {
    window.__ctxs = [];
    const C = window.AudioContext || window.webkitAudioContext;
    window.AudioContext = window.webkitAudioContext = function (...a) { const c = new C(...a); window.__ctxs.push(c); return c; };
    window.AudioContext.prototype = C.prototype;
    // tap everything that reaches the speakers, to measure that sound really comes out
    const connect = AudioNode.prototype.connect;
    AudioNode.prototype.connect = function (dest, ...rest) {
      if (dest instanceof AudioDestinationNode && !this.__tapped) {
        this.__tapped = true;
        const an = this.context.createAnalyser();
        an.fftSize = 2048;
        connect.call(this, an);
        (window.__taps = window.__taps || []).push(an);
      }
      return connect.call(this, dest, ...rest);
    };
  });
  const level = () => page.evaluate(() => Math.max(0, ...(window.__taps || []).map((an) => {
    const b = new Float32Array(an.fftSize);
    an.getFloatTimeDomainData(b);
    return Math.sqrt(b.reduce((s, v) => s + v * v, 0) / b.length);
  })));
  await page.goto('http://localhost:8766/index.html');
  await page.waitForSelector('canvas');
  for (let i = 0; i < 90 && !logs.some((t) => t.includes('[popple] scene') || t.includes('[popple] layout')); i++) await sleep(1000);
  await sleep(4000);
  const before = logs.filter((t) => t.includes('[popple] music'));
  const stateBefore = await page.evaluate(() => window.__ctxs.map((c) => c.state));
  const levelBefore = await level();
  if (before.length) errors.push('music started before any input: ' + before.join(' | '));
  if (levelBefore > 1e-4) errors.push('sound before any input: rms ' + levelBefore);
  await page.keyboard.press('ArrowDown');
  await sleep(2500);
  const after = logs.filter((t) => t.includes('[popple] music'));
  const stateAfter = await page.evaluate(() => window.__ctxs.map((c) => c.state));
  if (!after.some((t) => t.includes('unlocked'))) errors.push('the first key did not unlock the music');
  if (!after.some((t) => t.includes('[popple] music title'))) errors.push('the title track did not start after the first key');
  let levelAfter = 0;
  for (let i = 0; i < 80 && levelAfter < 1e-4; i++) { levelAfter = Math.max(levelAfter, await level()); await sleep(150); }
  if (levelAfter < 1e-4) errors.push('no sound reached the output after the first key (rms ' + levelAfter + ')');
  if (!stateAfter.includes('running')) errors.push('no running AudioContext after the first key: ' + stateAfter.join(','));
  console.log('before input:', JSON.stringify(stateBefore), 'music logs', before.length, 'output rms', levelBefore.toFixed(5));
  console.log('after input: ', JSON.stringify(stateAfter), after.join(' | '), 'output rms', levelAfter.toFixed(5));
  console.log(errors.length ? 'ERRORS:\n' + errors.join('\n') : 'web music ok, no console errors');
  await browser.close();
  server.close();
  process.exit(errors.length ? 1 : 0);
})();
