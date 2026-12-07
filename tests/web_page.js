#!/usr/bin/env node
// tests/web_page.js: the browser half of tests/web_smoke.py. One page in headless Chromium, driven
// by Playwright, run on cvcpkg's own packages:
//
//   PREFIX/bin/node tests/web_page.js PREFIX
//
// PREFIX is a cvcpkg prefix with `playwright` (its lib/node_modules/playwright-core), its
// `nodejs22` and `playwright-chromium-headless-shell` (share/ms-playwright, the revision this
// Playwright launches). PLAYWRIGHT_BROWSERS_PATH, when set, names another browsers directory.
//
// web_smoke.py writes one JSON request a line on stdin, {"op": ..., ...}, and reads one JSON reply
// a line on stdout, {"ok": true, "value": ...} or {"ok": false, "error": ...}:
//
//   goto url | wait_for_function expr timeout (value: whether it came true) | evaluate expr
//   type text delay | press key | click x y [delay: ms held] | screenshot path | console (the page's
//   lines so far)
//   init_script script (run in the page before its own scripts, from the next goto on)
//   wheel x y dy (the mouse wheel over x, y) | profile_start | profile_stop path (Chromium's
//   CPU profile so far, written to path; the value: the functions taking the most time) | close
'use strict';

const path = require('path');
const readline = require('readline');

const prefix = process.argv[2];
if (!prefix) {
  process.stderr.write('usage: node tests/web_page.js PREFIX\n');
  process.exit(2);
}
process.env.PLAYWRIGHT_BROWSERS_PATH ||= path.join(prefix, 'share', 'ms-playwright');
const { chromium } = require(path.join(prefix, 'lib', 'node_modules', 'playwright-core'));

async function main() {
  const browser = await chromium.launch({ headless: true });
  // WEB_PAGE_VIEWPORT=WxH: another size than 800x600 (tests/web_media.py's large window).
  const [vw, vh] = (process.env.WEB_PAGE_VIEWPORT || '800x600').split('x').map(Number);
  const page = await browser.newPage({ viewport: { width: vw, height: vh } });
  const lines = [];
  let cdp = null;
  page.on('console', (m) => lines.push(m.text()));
  const ops = {
    goto: (r) => page.goto(r.url).then(() => null),
    wait_for_function: (r) =>
      page.waitForFunction(r.expr, null, { timeout: r.timeout }).then(() => true, () => false),
    evaluate: (r) => page.evaluate(r.expr),
    type: (r) => page.keyboard.type(r.text, { delay: r.delay || 0 }),
    press: (r) => page.keyboard.press(r.key),
    click: (r) => page.mouse.click(r.x, r.y, { delay: r.delay || 0 }),
    init_script: (r) => page.addInitScript(r.script).then(() => null),
    wheel: (r) => page.mouse.move(r.x, r.y).then(() => page.mouse.wheel(0, r.dy)),
    screenshot: (r) => page.screenshot({ path: r.path }).then(() => null),
    profile_start: async () => {
      cdp = cdp || await page.context().newCDPSession(page);
      await cdp.send('Profiler.enable');
      await cdp.send('Profiler.setSamplingInterval', { interval: 1000 });
      await cdp.send('Profiler.start');
      return null;
    },
    profile_stop: async (r) => {
      const { profile } = await cdp.send('Profiler.stop');
      require('fs').writeFileSync(r.path, JSON.stringify(profile));
      // Self time by function, from the samples.
      const dt = {}, byId = {};
      for (const n of profile.nodes) byId[n.id] = n;
      for (let i = 0; i < profile.samples.length; i++)
        dt[profile.samples[i]] = (dt[profile.samples[i]] || 0) + (profile.timeDeltas[i] || 0);
      const self = {};
      for (const id in dt) {
        const f = byId[id].callFrame.functionName || '(anonymous)';
        self[f] = (self[f] || 0) + dt[id] / 1000;
      }
      return Object.entries(self).sort((a, b) => b[1] - a[1]).slice(0, r.top || 40)
        .map(([f, ms]) => [f, Math.round(ms)]);
    },
    console: () => lines.slice(),
    close: () => browser.close(),
  };
  const reply = (o) => process.stdout.write(JSON.stringify(o) + '\n');
  reply({ ok: true, value: browser.version() });
  for await (const line of readline.createInterface({ input: process.stdin })) {
    if (!line.trim()) continue;
    const r = JSON.parse(line);
    try {
      const value = await ops[r.op](r);
      reply({ ok: true, value: value === undefined ? null : value });
    } catch (e) {
      reply({ ok: false, error: String((e && e.message) || e) });
    }
    if (r.op === 'close') return;
  }
  await browser.close();
}

main().catch((e) => {
  process.stdout.write(JSON.stringify({ ok: false, error: String((e && e.message) || e) }) + '\n');
  process.exit(1);
});
