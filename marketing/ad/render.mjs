// Renders ad.html frame by frame with headless Chrome (DevTools protocol, no npm packages).
// Usage: node --experimental-websocket render.mjs <html[?speed=0.8]> <outDir> [fps=30] [seconds=9] [times=0.5,2,4]
import { spawn } from 'node:child_process';
import fs from 'node:fs';
import path from 'node:path';
import { pathToFileURL } from 'node:url';

const [, , htmlArg, outDir, fpsArg = '30', durArg = '9', timesArg] = process.argv;
const fps = Number(fpsArg), dur = Number(durArg);
const [W, H] = (process.env.SIZE || '1080x1920').split('x').map(Number);   // e.g. SIZE=1080x1440
const chrome = '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome';
const port = 9400 + Math.floor(Math.random() * 400);
fs.mkdirSync(outDir, { recursive: true });
const profile = fs.mkdtempSync(path.join(path.dirname(path.resolve(outDir)), 'chrome-'));

const proc = spawn(chrome, [
  '--headless=new', `--remote-debugging-port=${port}`, `--user-data-dir=${profile}`,
  '--hide-scrollbars', '--force-device-scale-factor=1', `--window-size=${W},${H}`,
  '--no-first-run', '--no-default-browser-check', '--allow-file-access-from-files', 'about:blank',
], { stdio: 'ignore' });

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
let target;
for (let i = 0; i < 100 && !target; i++) {
  try { target = (await (await fetch(`http://127.0.0.1:${port}/json/list`)).json()).find((t) => t.type === 'page'); }
  catch { await sleep(100); }
}
if (!target) { proc.kill(); throw new Error('Chrome did not start'); }

const ws = new WebSocket(target.webSocketDebuggerUrl);
await new Promise((r, j) => { ws.onopen = r; ws.onerror = j; });
let id = 0; const pending = new Map(); const waiters = [];
ws.onmessage = (m) => {
  const msg = JSON.parse(m.data);
  if (msg.id && pending.has(msg.id)) { const { res, rej } = pending.get(msg.id); pending.delete(msg.id); msg.error ? rej(new Error(JSON.stringify(msg.error))) : res(msg.result); }
  else if (msg.method) for (const w of waiters.splice(0)) w(msg);
};
const send = (method, params = {}) => new Promise((res, rej) => { const i = ++id; pending.set(i, { res, rej }); ws.send(JSON.stringify({ id: i, method, params })); });
const evaluate = async (expr) => { const r = await send('Runtime.evaluate', { expression: expr, awaitPromise: true, returnByValue: true }); if (r.exceptionDetails) throw new Error(JSON.stringify(r.exceptionDetails)); return r.result.value; };

await send('Page.enable');
await send('Emulation.setDeviceMetricsOverride', { width: W, height: H, deviceScaleFactor: 1, mobile: false });
const [htmlFile, query] = htmlArg.split('?');
await send('Page.navigate', { url: pathToFileURL(path.resolve(htmlFile)).href + (query ? '?' + query : '') });
for (let i = 0; i < 200; i++) { if (await evaluate('document.readyState === "complete" && typeof window.seek === "function"').catch(() => false)) break; await sleep(50); }
await evaluate('document.fonts.ready.then(() => Promise.all([...document.images].map(i => i.decode().catch(() => {}))))');

const times = timesArg ? timesArg.split(',').map(Number) : Array.from({ length: Math.round(fps * dur) }, (_, i) => i / fps);
const t0 = Date.now();
for (let i = 0; i < times.length; i++) {
  const t = times[i];
  await evaluate(`window.seek(${t}, ${Math.round(t * fps)})`);
  const { data } = await send('Page.captureScreenshot', { format: 'png', clip: { x: 0, y: 0, width: W, height: H, scale: 1 } });
  const name = timesArg ? `t_${t.toFixed(2)}.png` : `f_${String(i).padStart(4, '0')}.png`;
  fs.writeFileSync(path.join(outDir, name), Buffer.from(data, 'base64'));
  if (!timesArg && i % 30 === 0) process.stdout.write(`frame ${i}/${times.length}\n`);
}
console.log(`rendered ${times.length} frames in ${((Date.now() - t0) / 1000).toFixed(1)}s`);
ws.close(); proc.kill();
await new Promise((r) => proc.once('exit', r));
for (let i = 0; i < 10; i++) { try { fs.rmSync(profile, { recursive: true, force: true }); break; } catch { await sleep(200); } }
