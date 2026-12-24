  // A crow's caw, built sample by sample: a jittery pulse train from the syrinx with period doubling for the rasp,
  // breath noise, a hard "k" onset, and beak/throat resonances that glide from "k" into "aah". Returns mono samples.
  function synthCaws(sr, count, rnd = Math.random) {
    const gauss = () => (rnd() + rnd() + rnd() - 1.5) * 1.15;
    const caws = [];
    let total = .04;
    for (let n = 0; n < count; n++) {
      const dur = .27 + rnd() * .12, f0 = (470 + rnd() * 90) * (n === count - 1 && count > 2 ? .92 : 1);
      caws.push({ at: total, dur, f0, rasp: .45 + rnd() * .35 });
      total += dur + .16 + rnd() * .12;
    }
    total += .35;
    const N = Math.ceil(total * sr), out = new Float32Array(N);
    // two-pole resonator, coefficients updated per sample so formants can glide
    const res = () => ({ y1: 0, y2: 0 });
    const runRes = (s, x, f, bw) => {
      const r = Math.exp(-Math.PI * bw / sr), c = 2 * r * Math.cos(2 * Math.PI * f / sr);
      const y = (1 - r) * x + c * s.y1 - r * r * s.y2; s.y2 = s.y1; s.y1 = y; return y;
    };
    for (const cw of caws) {
      const s0 = Math.floor(cw.at * sr), L = Math.floor(cw.dur * sr);
      const R = [res(), res(), res(), res(), res()];
      let ph = 0, period = 0, amp = 1, last = 0, k = 0, am = 0, hp1 = 0, hpx = 0;
      // "k": a short burst of bright noise before the voice starts
      const kl = Math.floor(.014 * sr), ks = res();
      for (let i = 0; i < kl; i++) {
        const e = Math.sin(Math.PI * i / kl);
        const idx = s0 - kl + i; if (idx >= 0) out[idx] += runRes(ks, (rnd() * 2 - 1), 2600, 900) * e * 2.2;
      }
      for (let i = 0; i < L; i++) {
        const t = i / L;
        // pitch: quick rise, then a sag to the end
        const cont = t < .18 ? .9 + .16 * Math.sin(Math.PI / 2 * t / .18) : 1.06 - .22 * Math.pow((t - .18) / .82, 1.3);
        if (ph >= 1 || period === 0) {
          ph -= Math.floor(ph);
          period = 1 + gauss() * .04;                                    // jitter
          k++;
          amp = (k % 2 ? 1 : 1 - cw.rasp * (.6 + rnd() * .4)) * (1 + gauss() * .08); // period doubling + shimmer
        }
        ph += cw.f0 * cont / sr / period;
        // glottal-ish pulse: smooth opening, sharp closing; its slope carries the harmonics
        const open = ph < .62 ? Math.pow(Math.sin(Math.PI * ph / .62 / 2), 2) : Math.max(0, 1 - (ph - .62) / .08);
        const g = open * amp, dg = (g - last) * 6; last = g;
        am += ((rnd() * 2 - 1) - am) * .02;                               // slow irregular roughness
        const breath = (rnd() * 2 - 1) * (.3 + .7 * open) * .62;
        const src = (dg + breath) * (1 + am * 2.4);
        // resonances: F1 and F2 glide from the "k" toward "aah"
        const glide = Math.min(1, t / .3);
        const f1 = 820 + 430 * glide, f2 = 1650 + 380 * glide;
        let v = runRes(R[0], src, f1, 190) * 1.15 + runRes(R[1], src, f2, 210) * .8 +
                runRes(R[2], src, 2850, 300) * .45 + runRes(R[3], src, 3900, 420) * .18 + runRes(R[4], src, 560, 160) * .04;
        // envelope: hard attack, slight swell, quick release
        const env = Math.min(1, i / (.008 * sr)) * (t < .55 ? .85 + .15 * Math.sin(Math.PI * t / .55) : .85) *
                    (t > .84 ? .5 + .5 * Math.cos(Math.PI * (t - .84) / .16) : 1);
        v *= env;
        // crows have almost no low end
        const hp = .985 * (hp1 + v - hpx); hpx = v; hp1 = hp;
        out[s0 + i] += hp;
      }
    }
    let peak = 0;
    for (let i = 0; i < N; i++) { out[i] = Math.tanh(out[i] * 1.4); peak = Math.max(peak, Math.abs(out[i])); }
    for (let i = 0; i < N; i++) out[i] *= .92 / (peak || 1);
    return out;
  }
  // Open-air echo: a short decaying wash of noise with a couple of early reflections off trees and walls.
  function makeIR(sr) {
    const L = Math.floor(sr * 1.5), ch = [new Float32Array(L), new Float32Array(L)];
    for (const d of ch) {
      let lp = 0;
      for (let i = 0; i < L; i++) {
        const t = i / sr, a = .02 + .3 * Math.min(1, t / .6);
        lp += ((Math.random() * 2 - 1) - lp) * (1 - a);
        d[i] = lp * Math.exp(-t / .32) * .6;
      }
      for (const [ms, g] of [[0, 1], [23, .35], [41, .25], [67, .15]]) d[Math.floor(ms / 1000 * sr)] += g * (d === ch[1] ? .9 : 1);
    }
    return ch;
  }
