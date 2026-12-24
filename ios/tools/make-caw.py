"""Synthesizes a crow calling 3 times: a buzzy sawtooth that rises then sags, pushed through
throat-like formant filters, with a rattle of noise and a short echo. Same recipe as the web page.
Writes a mono WAV; convert to CAF with:
  ffmpeg -i caw.wav -c:a pcm_s16le ios/MetalAlarm/Resources/Sounds/crow-caw.caf
"""
import math, random, struct, sys, wave

SR = 22050
random.seed(13)
N = int(SR * 2.6)
out = [0.0] * N

def bandpass(f, q):
    w = 2 * math.pi * f / SR; al = math.sin(w) / (2 * q); a0 = 1 + al
    return [al / a0, 0, -al / a0, -2 * math.cos(w) / a0, (1 - al) / a0]

def run(c, xs):
    b0, b1, b2, a1, a2 = c; x1 = x2 = y1 = y2 = 0.0; ys = []
    for x in xs:
        y = b0 * x + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
        x2, x1, y2, y1 = x1, x, y1, y; ys.append(y)
    return ys

t0 = 0.05
for n in range(3):
    dur = random.uniform(.3, .4); f0 = random.uniform(500, 580) * (.94 if n == 2 else 1)
    L = int(dur * SR); src = []; ph = ph2 = 0.0; lfo = random.uniform(62, 84)
    for i in range(L):
        t = i / SR; k = t / dur
        f = f0 * (.82 + (1.14 - .82) * k / .22) if k < .22 else f0 * (1.14 - (1.14 - .78) * (k - .22) / .78)
        ph += f / SR; ph2 += f * .45 / SR
        s = 2 * (ph - math.floor(ph + .5)) + .25 * (1 if (ph2 % 1) < .5 else -1)
        s = math.tanh(s * 5) + .5 * random.uniform(-1, 1)
        s *= .65 + .35 * math.sin(2 * math.pi * lfo * t)
        src.append(s)
    mix = [0.0] * L
    for f, q, a in ((1150, 5, .9), (2350, 6, .55), (700, 3, .4)):
        for i, y in enumerate(run(bandpass(f * random.uniform(.95, 1.05), q), src)):
            mix[i] += y * a * 2.2
    s0 = int(t0 * SR)
    for i in range(L):
        k = i / L; env = min(1, i / (.025 * SR)) * (1 - .25 * k / .6 if k < .6 else .75 * (1 - (k - .6) / .4))
        if s0 + i < N: out[s0 + i] += mix[i] * env
    t0 += dur + random.uniform(.16, .26)

# short echo
d = int(.19 * SR)
for i in range(d, N): out[i] += out[i - d] * .22
peak = max(abs(v) for v in out) or 1
pcm = [int(v / peak * .95 * 32000) for v in out]
with wave.open(sys.argv[1] if len(sys.argv) > 1 else 'caw.wav', 'wb') as w:
    w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
    w.writeframes(struct.pack('<%dh' % len(pcm), *pcm))
