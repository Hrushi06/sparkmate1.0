// Synthesized sound design + music bed for the 9 s Sparkmate ad, timed to ad.html.
// Usage: node audio.mjs out.wav [stretch=1]   (1.25 = the 20% slower cut)
import fs from 'node:fs';

const TS = Number(process.argv[3] || 1);   // time stretch: score times are written for the 9 s cut
const SR = 48000, DUR = 9.0 * TS, N = Math.round(SR * DUR);
const bus = () => [new Float32Array(N), new Float32Array(N)];
const FX = bus(), MUS = bus(), DRM = bus(), SEND = bus();
let seed = 20261128;
const rnd = () => (seed = (seed * 16807) % 2147483647) / 2147483647;
const nz = () => rnd() * 2 - 1;
const TAU = Math.PI * 2;

function emit(b, t0, len, gen, { gain = 1, pan = 0, send = 0 } = {}) {
  const i0 = Math.round(t0 * TS * SR), n = Math.round(len * SR);
  for (let k = 0; k < n; k++) {
    const i = i0 + k; if (i < 0 || i >= N) continue;
    const tt = k / SR, u = k / n;
    const v = gen(tt, u) * gain;
    const p = typeof pan === 'function' ? pan(u) : pan;
    const gl = Math.cos((p + 1) * Math.PI / 4), gr = Math.sin((p + 1) * Math.PI / 4);
    b[0][i] += v * gl; b[1][i] += v * gr;
    if (send) { SEND[0][i] += v * gl * send; SEND[1][i] += v * gr * send; }
  }
}
// TPT state-variable filter (stable under fast sweeps)
function svf() {
  let a = 0, b = 0;
  return (x, f, q = .707) => {
    const g = Math.tan(Math.PI * Math.min(f, SR * .45) / SR), k = 1 / q;
    const a1 = 1 / (1 + g * (g + k)), a2 = g * a1, a3 = g * a2;
    const v3 = x - b, v1 = a1 * a + a2 * v3, v2 = b + a2 * a + a3 * v3;
    a = 2 * v1 - a; b = 2 * v2 - b;
    return { lp: v2, bp: v1, hp: x - k * v1 - v2 };
  };
}

/* ---------------- instruments ---------------- */
function kick(t, g = 1, b = DRM) {
  let ph = 0;
  emit(b, t, .5, (tt) => { const f = 46 + 110 * Math.exp(-tt * 30); ph += TAU * f / SR; return Math.tanh(1.6 * (Math.sin(ph) * Math.exp(-tt * 7) + nz() * Math.exp(-tt * 500) * .3)); }, { gain: g });
}
function boom(t, g = 1) {
  let ph = 0; const f1 = svf();
  emit(FX, t, 2.0, (tt) => {
    const f = 30 + 46 * Math.exp(-tt * 4.5); ph += TAU * f / SR;
    const body = Math.sin(ph) * Math.exp(-tt * 2.2) * (1 - Math.exp(-tt * 400));
    const air = f1(nz(), 260).lp * Math.exp(-tt * 7) * .9;
    return Math.tanh(1.3 * (body + air));
  }, { gain: g, send: .25 });
}
function whoosh(t, len, f0, f1, g, p0 = 0, p1 = 0, q = 1.1, send = .3) {
  len *= TS; const fl = svf();
  emit(FX, t, len, (tt, u) => {
    const f = f0 * Math.pow(f1 / f0, u);
    const env = Math.pow(Math.sin(Math.PI * Math.pow(u, .75)), 2);
    return fl(nz(), f, q).bp * env * 2.2;
  }, { gain: g, pan: (u) => p0 + (p1 - p0) * u, send });
}
function pop(t, f, g = .5, pan = 0) {
  let ph = 0;
  emit(FX, t, .16, (tt) => { const fr = f * (1 + .9 * Math.exp(-tt * 55)); ph += TAU * fr / SR; return (Math.sin(ph) + .2 * Math.sin(2 * ph)) * Math.exp(-tt * 30) * (1 - Math.exp(-tt * 3000)); }, { gain: g, pan, send: .15 });
}
function tick(t, f, g = .2, pan = 0) {
  emit(FX, t, .04, (tt) => Math.sin(TAU * f * tt) * Math.exp(-tt * 160), { gain: g, pan });
}
function bell(t, f, g = .3, dec = 1.6, pan = 0, b = FX, send = .45) {
  const R = [1, 2.0, 2.76, 4.07, 5.43, 6.8], A = [1, .5, .38, .22, .12, .06];
  emit(b, t, dec * 1.6, (tt) => {
    let v = 0; for (let i = 0; i < R.length; i++) v += A[i] * Math.sin(TAU * f * R[i] * tt) * Math.exp(-tt * (1 + i * .9) / dec);
    return v * (1 - Math.exp(-tt * 1500)) * .5;
  }, { gain: g, pan, send });
}
function pluck(t, f, g = .25, pan = 0, len = 1.1) {
  const P = Math.max(2, Math.round(SR / f - .5)); const buf = new Float32Array(P);
  let prev = 0; for (let i = 0; i < P; i++) { prev = .5 * prev + .5 * nz(); buf[i] = prev; }
  let idx = 0;
  emit(MUS, t, len, (tt) => {
    const cur = buf[idx], nxt = buf[(idx + 1) % P];
    buf[idx] = .4985 * (cur + nxt); idx = (idx + 1) % P;
    return (cur * 1.4 + .35 * Math.sin(TAU * f * tt) * Math.exp(-tt * 4)) * Math.min(1, tt * 400);
  }, { gain: g, pan, send: .35 });
}
function pad(t0, t1, freqs, g = .05) {
  const hold = (t1 - t0) * TS, len = hold + .7;
  freqs.forEach((f, vi) => {
    const fl = svf(); let p1 = rnd(), p2 = rnd();
    emit(MUS, t0, len, (tt) => {
      p1 = (p1 + f * 1.003 / SR) % 1; p2 = (p2 + f * .997 / SR) % 1;
      const saw = (2 * p1 - 1) + (2 * p2 - 1);
      const env = Math.min(1, tt / .35) * (tt > hold ? Math.max(0, 1 - (tt - hold) / .7) : 1);
      return fl(saw, 1400 + 500 * Math.sin(tt * 2), .8).lp * env;
    }, { gain: g, pan: (vi % 2 ? .35 : -.35), send: .5 });
  });
}
function bass(t, f, g = .3, len = .45) {
  emit(MUS, t, len, (tt) => (Math.sin(TAU * f * tt) + .25 * Math.sin(TAU * 2 * f * tt)) * Math.exp(-tt * 4.5) * Math.min(1, tt * 300), { gain: g });
}
function snap(t, g = .3) {
  const fl = svf();
  emit(DRM, t, .25, (tt) => { const e = Math.exp(-tt * 38) + .6 * Math.exp(-Math.max(0, tt - .009) * 60) * (tt > .009) + .4 * Math.exp(-Math.max(0, tt - .018) * 60) * (tt > .018); return fl(nz(), 1700, .9).bp * e * 2.5; }, { gain: g, send: .35 });
}
function hat(t, g = .08, pan = .2) {
  const fl = svf();
  emit(DRM, t, .06, (tt) => fl(nz(), 8500, .7).hp * Math.exp(-tt * 85), { gain: g, pan });
}
function riser(t, len, g = .25) {
  len *= TS; const fl = svf(); let ph = 0;
  emit(FX, t, len, (tt, u) => {
    const f = 200 * Math.pow(5, u); ph += TAU * f / SR;
    return (fl(nz(), 500 * Math.pow(14, u), 1.2).bp * 1.6 + Math.sin(ph) * .25) * u * u;
  }, { gain: g, pan: (u) => Math.sin(u * 9) * .3, send: .4 });
}
function shimmer(t, len, g = .06, count = 26) {
  for (let i = 0; i < count; i++) { const tt = t + rnd() * len; bell(tt, 2400 + rnd() * 3200, g * (1 - (tt - t) / len * .7), .35, nz() * .8); }
}
function thwip(t, g = .5, p0 = -.7, p1 = .7) {
  whoosh(t, .26, 900, 7000, g, p0, p1, 2.2, .2);
  let ph = 0;
  emit(FX, t, .26 * TS, (tt, u) => { const f = 700 * Math.pow(3.6, u); ph += TAU * f / SR; return Math.sin(ph) * Math.sin(Math.PI * u) * .35; }, { gain: g, pan: (u) => p0 + (p1 - p0) * u });
}
function dun(t, f = 98, g = .5) {
  emit(FX, t, 1.0, (tt) => (Math.sin(TAU * f * tt) + .3 * Math.sin(TAU * f * 2.01 * tt)) * Math.exp(-tt * 3.2) * Math.min(1, tt * 200), { gain: g, send: .5 });
}

/* ---------------- score (times match ad.html) ---------------- */
// 0.00–1.30 hook: dark drone + slams
const droneF = svf();
emit(FX, 0, 1.36 * TS, (tt) => {
  const trem = .75 + .25 * Math.sin(TAU * 4 * tt);
  const env = Math.min(1, tt / .08) * (tt > 1.22 * TS ? Math.max(0, 1 - (tt - 1.22 * TS) / (.14 * TS)) : 1);
  return (Math.sin(TAU * 55 * tt) * .6 + Math.sin(TAU * 82.4 * tt) * .3 + droneF(nz(), 180).lp * .9) * trem * env;
}, { gain: .24 });
[0.10, 0.43, 0.76].forEach((t, i) => { kick(t, .85, FX); whoosh(t - .02, .22, 3200, 700, .5, .35, -.7, 1.4, .1); tick(t, 2000 - i * 200, .12); });
whoosh(1.07, .24, 2600, 600, .35, .3, -.7, 1.4, .1);
dun(1.04, 92.5, .55);
riser(1.02, .30, .22);
// 1.30 arrow strike, 1.52 impact
thwip(1.30, .65, -.8, .8);
boom(1.52, .95);
shimmer(1.54, .7, .05, 18);
whoosh(1.66, .5, 300, 2200, .28, 0, 0, .9);           // phone rises
// UI moments
pop(2.30, 880, .32, -.4);
pop(2.54, 990, .3, .4);
for (let i = 0; i < 12; i++) tick(2.62 + .7 * (1 - Math.pow(1 - i / 12, 2)), 1300 + i * 90, .07, .4);
pop(2.88, 1175, .3, -.4);
tick(3.24, 3200, .25); pop(3.25, 520, .22);             // tap on Like
pop(3.37, 300, .3);                                       // stamp
whoosh(3.50, .34, 700, 3600, .45, -.5, .8, 1.3, .2);    // swipe right
whoosh(4.18, .46, 250, 5200, .42, 0, 0, 1, .3);         // push-in
riser(4.30, .58, .3);
// 4.88 it's a spark
boom(4.88, .8);
[1760, 2217.5, 2637, 3520].forEach((f, i) => bell(4.90 + i * .055, f, .22, 1.5, (i - 1.5) * .3));
shimmer(4.92, .9, .055, 30);
pop(5.58, 760, .26, .4);                                 // icebreaker sent
[5.98, 6.08, 6.18].forEach((t) => tick(t, 1800, .06, -.4)); // typing
bell(6.28, 1318.5, .2, .8, -.4); bell(6.36, 1760, .18, .9, -.4); // reply ding
whoosh(6.66, .42, 300, 4200, .4, 0, 0, 1, .3);          // iris
pop(6.82, 420, .3);                                      // heart grows into the logo
thwip(7.16, .55, -.7, .2);                               // logo arrow
boom(7.38, .9); kick(7.38, .9, FX);
shimmer(7.40, 1.0, .06, 30);
pop(7.95, 660, .25);                                     // CTA
whoosh(8.36, .5, 3000, 9000, .12, -.5, .5, 1.5, .4);    // shine

// music: A major, 120 bpm. Grid 1 from the impact, break into the match, grid 2 resynced on the match hit.
const n = (s) => 440 * Math.pow(2, s / 12);              // semitones from A4
const CH = {
  A: { arp: [0, 4, 7, 12], pad: [-12, -8, -5, 0], root: -36 },
  Fsm: { arp: [-3, 0, 4, 9], pad: [-15, -12, -8, -3], root: -39 },
  E: { arp: [-5, -1, 2, 7], pad: [-17, -13, -10, -5], root: -41 },
  D: { arp: [-7, -3, 0, 5], pad: [-19, -15, -12, -7], root: -43 },
};
const sections = [
  { c: 'A', t0: 1.52, t1: 3.52, beats: true }, { c: 'Fsm', t0: 3.52, t1: 4.28, beats: true },
  { c: 'E', t0: 4.28, t1: 4.88, beats: false },
  { c: 'D', t0: 4.88, t1: 6.88, beats: true }, { c: 'E', t0: 6.88, t1: 7.38, beats: true },
  { c: 'A', t0: 7.38, t1: 9.0, beats: true },
];
const pattern = [0, 1, 2, 3, 2, 1, 2, 3];
sections.forEach(({ c, t0, t1, beats }) => {
  const ch = CH[c];
  pad(t0, Math.min(t1, 8.9), ch.pad.map(n), c === 'A' && t0 > 7 ? .05 : .038);
  if (!beats) { bass(t0, n(ch.root), .32, (t1 - t0) * TS + .2); return; }
  let i = 0;
  for (let t = t0; t < t1 - .01 && t < 8.85; t += .25, i++) {
    const note = n(ch.arp[pattern[i % 8]]) * (i % 8 === 3 ? 2 : 1);
    pluck(t, note, .16, (i % 2 ? .45 : -.45));
    pluck(t + .375, note, .05, (i % 2 ? -.6 : .6));         // dotted-eighth echo
    if (i % 2 === 0) { bass(t, n(ch.root), .3); }
  }
});
const grid = (a, b) => { const r = []; for (let t = a; t < b - .01; t += .5) r.push(t); return r; };
const beats1 = grid(1.52, 4.28), beats2 = grid(4.88, 8.9);
const kicks = [...beats1, ...beats2].map((k) => k * TS);
beats1.forEach((t, k) => { if (k) kick(t, .55); hat(t + .25, .07, .3); if (k % 2) snap(t, .22); });
beats2.forEach((t, k) => { if (k) kick(t, .55); hat(t + .25, .07, -.3); if (k % 2) snap(t, .22); });

/* ---------------- mix ---------------- */
// sidechain the music to the kicks
for (let i = 0; i < N; i++) {
  const t = i / SR; let duck = 1;
  for (const k of kicks) { if (t >= k && t < k + .4) duck = Math.min(duck, 1 - .45 * Math.exp(-(t - k) * 10)); }
  MUS[0][i] *= duck; MUS[1][i] *= duck;
}
// Freeverb-style reverb on the send bus
function reverb(inp, spread) {
  const combs = [1557, 1617, 1491, 1422, 1277, 1356].map((d) => ({ b: new Float32Array(Math.round((d + spread) * SR / 44100)), i: 0, f: 0 }));
  const aps = [556, 441, 341].map((d) => ({ b: new Float32Array(Math.round((d + spread) * SR / 44100)), i: 0 }));
  const out = new Float32Array(N);
  for (let n2 = 0; n2 < N; n2++) {
    const x = inp[n2] * .015; let y = 0;
    for (const c of combs) { const o = c.b[c.i]; c.f = o * .7 + c.f * .3; c.b[c.i] = x + c.f * .84; c.i = (c.i + 1) % c.b.length; y += o; }
    for (const a of aps) { const o = a.b[a.i]; const v = -y + o; a.b[a.i] = y + o * .5; a.i = (a.i + 1) % a.b.length; y = v; }
    out[n2] = y;
  }
  return out;
}
const wet = [reverb(SEND[0], 0), reverb(SEND[1], 23)];
const L = new Float32Array(N), R = new Float32Array(N);
for (let i = 0; i < N; i++) {
  L[i] = FX[0][i] + MUS[0][i] * 1.35 + DRM[0][i] * 1.05 + wet[0][i] * 2.2;
  R[i] = FX[1][i] + MUS[1][i] * 1.35 + DRM[1][i] * 1.05 + wet[1][i] * 2.2;
}
// gentle bus glue + limiter-ish soft clip, then normalise to -1 dBFS
let peak = 0;
for (let i = 0; i < N; i++) { L[i] = Math.tanh(L[i] * 1.1); R[i] = Math.tanh(R[i] * 1.1); peak = Math.max(peak, Math.abs(L[i]), Math.abs(R[i])); }
const norm = .89 / peak;
const fadeIn = Math.round(.004 * SR), fadeOut = Math.round(.18 * SR);
const pcm = Buffer.alloc(N * 4);
for (let i = 0; i < N; i++) {
  let g = norm; if (i < fadeIn) g *= i / fadeIn; if (i > N - fadeOut) g *= (N - i) / fadeOut;
  const d = () => (rnd() - rnd()) / 32768;
  pcm.writeInt16LE(Math.max(-32768, Math.min(32767, Math.round((L[i] * g + d()) * 32767))), i * 4);
  pcm.writeInt16LE(Math.max(-32768, Math.min(32767, Math.round((R[i] * g + d()) * 32767))), i * 4 + 2);
}
const hdr = Buffer.alloc(44);
hdr.write('RIFF', 0); hdr.writeUInt32LE(36 + pcm.length, 4); hdr.write('WAVE', 8); hdr.write('fmt ', 12);
hdr.writeUInt32LE(16, 16); hdr.writeUInt16LE(1, 20); hdr.writeUInt16LE(2, 22); hdr.writeUInt32LE(SR, 24);
hdr.writeUInt32LE(SR * 4, 28); hdr.writeUInt16LE(4, 32); hdr.writeUInt16LE(16, 34); hdr.write('data', 36); hdr.writeUInt32LE(pcm.length, 40);
fs.writeFileSync(process.argv[2] || 'ad_audio.wav', Buffer.concat([hdr, pcm]));
console.log(`wrote ${(N / SR).toFixed(2)}s, peak before norm ${peak.toFixed(3)}`);
