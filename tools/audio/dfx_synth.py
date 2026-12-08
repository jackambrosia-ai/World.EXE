"""Destruction FX v1 (Session 4): ORIGINAL procedural sound prototypes for WORLD.EXE.

Every sound is synthesised from code below (numpy only: noise, filters, modal resonators, envelopes, a synthetic
reverb). No recordings, samples or third-party libraries are used, so the licence is simply "original work made for
WORLD.EXE"; the seed of every file is recorded in the manifest so each file can be regenerated bit-for-bit.

Run (Blender's bundled Python has numpy):
  "C:/Program Files/Blender Foundation/Blender 5.3/5.3/python/bin/python.exe" tools/audio/dfx_synth.py <out_dir>
Outputs: <out_dir>/wav/*.wav (44.1 kHz, 16-bit, mono), <out_dir>/manifest.json,
         and src/StarterPlayer/StarterPlayerScripts/WORLD_EXE/CoreRound/DFX/SfxBank.luau (the runtime bank).
"""
import json, os, sys, wave, hashlib
import numpy as np

SR = 44100
OUT = sys.argv[1] if len(sys.argv) > 1 else "audio_out"
REPO = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
WAV = os.path.join(OUT, "wav")
os.makedirs(WAV, exist_ok=True)

rng = np.random.default_rng(0)


def T(sec):
    return np.arange(int(SR * sec)) / SR


def noise(sec):
    return rng.standard_normal(int(SR * sec))


def fft_filter(x, gain_fn):
    n = len(x)
    N = 1 << int(np.ceil(np.log2(max(n, 2))))
    X = np.fft.rfft(x, N)
    f = np.fft.rfftfreq(N, 1 / SR)
    y = np.fft.irfft(X * gain_fn(f), N)[:n]
    return y


def bp(x, lo, hi, slope=2.0):
    def g(f):
        f = np.maximum(f, 1.0)
        a = 1 / (1 + (lo / f) ** (2 * slope))
        b = 1 / (1 + (f / hi) ** (2 * slope))
        return a * b
    return fft_filter(x, g)


def lp(x, hi, slope=2.0):
    return fft_filter(x, lambda f: 1 / (1 + (np.maximum(f, 1) / hi) ** (2 * slope)))


def hp(x, lo, slope=2.0):
    return fft_filter(x, lambda f: 1 / (1 + (lo / np.maximum(f, 1)) ** (2 * slope)))


def env_exp(sec, decay, attack=0.002):
    t = T(sec)
    a = np.clip(t / max(attack, 1e-4), 0, 1)
    return a * np.exp(-t / decay)


def pad(x, sec):
    n = int(SR * sec)
    if len(x) >= n:
        return x[:n]
    return np.concatenate([x, np.zeros(n - len(x))])


def mix(*parts, length=None):
    L = length or max(len(p) for p in parts)
    out = np.zeros(L)
    for p in parts:
        out[: min(L, len(p))] += p[: min(L, len(p))]
    return out


def place(dst, src, at_sec, gain=1.0):
    i = int(at_sec * SR)
    if i >= len(dst):
        return dst
    j = min(len(dst), i + len(src))
    dst[i:j] += src[: j - i] * gain
    return dst


def modal(freqs, decays, amps, sec, jitter=0.0):
    t = T(sec)
    y = np.zeros_like(t)
    for f, d, a in zip(freqs, decays, amps):
        f = f * (1 + jitter * rng.uniform(-1, 1))
        y += a * np.sin(2 * np.pi * f * t + rng.uniform(0, 6.28)) * np.exp(-t / d)
    return y


def click(sec=0.004, bright=6000):
    x = noise(sec) * env_exp(sec, sec / 4, 0.0002)
    return hp(x, bright * 0.3)


def sweep_sine(f0, f1, sec, decay, curve=3.0):
    t = T(sec)
    f = f1 + (f0 - f1) * np.exp(-t * curve / sec * 3)
    ph = 2 * np.pi * np.cumsum(f) / SR
    return np.sin(ph) * np.exp(-t / decay)


def reverb(x, size=0.6, wet=0.25, tone=4000):
    ir_len = size * 1.6
    ir = noise(ir_len) * np.exp(-T(ir_len) / (size / 3.0))
    ir = lp(ir, tone)
    ir[: int(0.012 * SR)] *= np.linspace(0, 1, int(0.012 * SR))  # pre-delay softness
    ir /= np.sqrt(np.sum(ir ** 2)) + 1e-9
    n = len(x) + len(ir)
    N = 1 << int(np.ceil(np.log2(n)))
    y = np.fft.irfft(np.fft.rfft(x, N) * np.fft.rfft(ir, N), N)[:n]
    return np.concatenate([x, np.zeros(len(ir))]) * (1 - wet) + y * wet * 1.0


def sat(x, drive=1.5):
    return np.tanh(x * drive) / np.tanh(drive)


def grains(sec, n, make, t_fn=None, gain_fn=None):
    out = np.zeros(int(SR * sec))
    for i in range(n):
        u = rng.random()
        at = t_fn(u) if t_fn else u * sec
        g = gain_fn(at) if gain_fn else 1.0
        place(out, make(), at, g)
    return out


def norm(x, peak=0.89):
    m = np.max(np.abs(x)) + 1e-9
    return x / m * peak


def fade_tail(x, sec=0.03):
    n = min(len(x), int(sec * SR))
    x[-n:] *= np.linspace(1, 0, n)
    return x


# ---------------------------------------------------------------------------------------------------- material bits
def rubble_tail(sec, n, lo=900, hi=5000, dens_decay=0.35, gain=0.35):
    def g():
        L = rng.uniform(0.004, 0.02)
        x = noise(L) * env_exp(L, L / 3, 0.0003)
        f0 = rng.uniform(lo, hi)
        return bp(x, f0 * 0.6, f0 * 1.6)
    return grains(sec, n, g, t_fn=lambda u: -dens_decay * np.log(1 - u * 0.97), gain_fn=lambda at: gain * np.exp(-at / (sec * 0.5)) * rng.uniform(0.3, 1))


def stone_break(var):
    L = 2.2
    thump = sweep_sine(110, 48, 0.5, 0.12) * 0.9
    body = bp(noise(0.5), 200, 2600) * env_exp(0.5, 0.09, 0.001) * 0.9
    crack = place(np.zeros(int(SR * 0.05)), click(0.006, 5000), 0) * 1.6
    crunch = grains(0.35, 40, lambda: bp(noise(0.012), 600, 4200) * env_exp(0.012, 0.004), gain_fn=lambda at: np.exp(-at / 0.12) * 0.7)
    tail = rubble_tail(L - 0.2, 70 + var * 10, 700, 4500, 0.35, 0.45)
    dust = hp(noise(L), 3000) * env_exp(L, 0.5, 0.05) * 0.04
    x = mix(thump, body, crack, crunch, place(np.zeros(int(SR * L)), tail, 0.06), dust, length=int(SR * L))
    return reverb(sat(x, 1.4), 0.5, 0.18, 3500)


def stone_hit(var):
    L = 0.45
    x = mix(click(0.004, 6000) * 1.2, bp(noise(0.12), 500, 3800) * env_exp(0.12, 0.025) * 0.8,
            sweep_sine(220, 120, 0.08, 0.02) * 0.4, place(np.zeros(int(SR * L)), rubble_tail(0.3, 8, 1500, 6000, 0.12, 0.25), 0.04), length=int(SR * L))
    return reverb(x, 0.25, 0.12)


def stone_crack(var):
    L = 0.8
    x = mix(click(0.005, 4000) * 1.4, bp(noise(0.3), 300, 3000) * env_exp(0.3, 0.06) * 0.7,
            sweep_sine(150, 70, 0.25, 0.07) * 0.5, place(np.zeros(int(SR * L)), rubble_tail(0.6, 14, 900, 4000, 0.2, 0.3), 0.05), length=int(SR * L))
    return reverb(x, 0.4, 0.15)


def concrete_break(var):
    x = stone_break(var)
    L = len(x) / SR
    crumble = hp(noise(L), 1200) * np.clip(env_exp(L, 0.35, 0.08), 0, 1) * 0.12
    ping = place(np.zeros(len(x)), modal([870 + 40 * var, 2310, 4020], [0.35, 0.2, 0.1], [0.12, 0.06, 0.03], 0.6), 0.25 + 0.05 * var)
    thump = sweep_sine(85, 40, 0.6, 0.16) * 0.6
    return mix(x * 0.9, crumble, ping, thump)


def concrete_hit(var):
    return mix(stone_hit(var) * 0.9, hp(noise(0.25), 2000) * env_exp(0.25, 0.06) * 0.15)


def concrete_crack(var):
    return mix(stone_crack(var), hp(noise(0.5), 1500) * env_exp(0.5, 0.15, 0.02) * 0.1)


def wood_knock(f0, dec=0.05):
    return modal([f0, f0 * 2.31, f0 * 3.9, f0 * 5.6], [dec, dec * 0.6, dec * 0.4, dec * 0.3], [1, 0.5, 0.25, 0.12], dec * 5, 0.03)


def wood_snap():
    L = 0.06
    x = noise(L) * env_exp(L, 0.008, 0.0003)
    return mix(bp(x, 900, 7000) * 1.2, wood_knock(rng.uniform(250, 520), 0.02) * 0.5)


def wood_break(var):
    L = 2.0
    out = np.zeros(int(SR * L))
    t = 0.0
    for i in range(10 + var * 2):  # splintering crackle, accelerating then sparse
        place(out, wood_snap(), t, rng.uniform(0.4, 1.0) * (1.0 if i < 4 else 0.6))
        t += rng.uniform(0.005, 0.03) if i < 7 else rng.uniform(0.03, 0.09)
    place(out, sweep_sine(140, 70, 0.3, 0.07) * 0.8, 0)
    place(out, bp(noise(0.4), 300, 2500) * env_exp(0.4, 0.07) * 0.6, 0)
    for _ in range(9):  # boards clattering down
        place(out, wood_knock(rng.uniform(180, 420), rng.uniform(0.03, 0.07)) * 0.5, rng.uniform(0.35, 1.6), rng.uniform(0.3, 0.9))
    return reverb(out, 0.45, 0.16, 3000)


def wood_hit(var):
    L = 0.4
    x = mix(wood_knock(rng.uniform(200, 320), 0.05), wood_snap() * 0.8, length=int(SR * L))
    return reverb(x, 0.25, 0.1)


def wood_crack(var):
    L = 0.7
    out = np.zeros(int(SR * L))
    t = 0
    for _ in range(5):
        place(out, wood_snap(), t, rng.uniform(0.5, 1))
        t += rng.uniform(0.01, 0.05)
    place(out, sweep_sine(180, 90, 0.3, 0.06) * 0.6, 0)
    # creak
    tt = T(0.4)
    creak = bp(np.sign(np.sin(2 * np.pi * (90 + 30 * np.sin(2 * np.pi * 3 * tt)) * tt)) * 0.3, 200, 1800) * env_exp(0.4, 0.15, 0.05)
    place(out, creak * 0.4, 0.12)
    return reverb(out, 0.35, 0.14)


def tinkle(fmin=2500, fmax=9000):
    f = rng.uniform(fmin, fmax)
    return modal([f, f * 1.47, f * 2.13], [rng.uniform(0.02, 0.12), 0.03, 0.02], [1, 0.4, 0.2], 0.25, 0.02)


def glass_break(var):
    L = 2.2
    out = np.zeros(int(SR * L))
    place(out, click(0.004, 8000) * 1.6, 0)
    place(out, hp(noise(0.4), 3500) * env_exp(0.4, 0.06) * 0.7, 0.002)
    place(out, sweep_sine(160, 80, 0.15, 0.04) * 0.4, 0)
    burst = grains(0.25, 90, lambda: tinkle(), gain_fn=lambda at: np.exp(-at / 0.1) * rng.uniform(0.2, 0.7))
    place(out, burst, 0.003)
    tail = grains(L - 0.3, 40 + var * 6, lambda: tinkle(2000, 7000), t_fn=lambda u: 0.25 + -0.45 * np.log(1 - u * 0.95), gain_fn=lambda at: 0.35 * np.exp(-at / 0.8) * rng.uniform(0.3, 1))
    out = mix(out, tail)
    return reverb(out, 0.5, 0.2, 7000)


def glass_hit(var):
    L = 0.4
    x = mix(click(0.003, 8000) * 1.2, tinkle(3000, 7000) * 0.6, place(np.zeros(int(SR * L)), grains(0.15, 6, lambda: tinkle(), gain_fn=lambda a: 0.25), 0.02), length=int(SR * L))
    return reverb(x, 0.25, 0.15, 8000)


def glass_crack(var):
    L = 0.6
    x = mix(click(0.003, 8000), hp(noise(0.12), 4000) * env_exp(0.12, 0.02) * 0.4, grains(0.4, 10, lambda: tinkle(4000, 9000), gain_fn=lambda a: 0.2 * np.exp(-a / 0.15)), length=int(SR * L))
    # high "tick" of the crack spreading
    x = place(x, grains(0.15, 12, lambda: click(0.002, 9000) * 0.4), 0.01)
    return reverb(x, 0.3, 0.15, 8000)


def metal_clang(f0, dec=0.9):
    ratios = [1, 2.32, 4.25, 6.63, 9.38, 12.9]
    return modal([f0 * r for r in ratios], [dec, dec * 0.7, dec * 0.5, dec * 0.35, dec * 0.25, dec * 0.15], [1, 0.7, 0.45, 0.3, 0.2, 0.1], dec * 3, 0.01)


def metal_break(var):
    L = 2.4
    out = np.zeros(int(SR * L))
    place(out, click(0.005, 4000) * 1.3, 0)
    place(out, metal_clang(rng.uniform(160, 240), 0.7) * 0.6, 0)
    # tearing: noise through a moving resonance (pitch glides down)
    tl = 0.45
    tt = T(tl)
    fc = 2600 * np.exp(-tt * 2.5) + 500
    car = np.sin(2 * np.pi * np.cumsum(fc) / SR)
    tear = hp(noise(tl), 800) * (0.5 + 0.5 * car) * env_exp(tl, 0.15, 0.01)
    place(out, bp(tear, 400, 6000) * 0.6, 0.02)
    place(out, sweep_sine(120, 55, 0.4, 0.1) * 0.6, 0)
    for _ in range(4):
        place(out, metal_clang(rng.uniform(300, 700), rng.uniform(0.15, 0.35)) * 0.35, rng.uniform(0.5, 1.6))
    sizzle = grains(0.8, 60, lambda: click(0.002, 9000) * 0.5, gain_fn=lambda a: 0.4 * np.exp(-a / 0.3))
    place(out, sizzle, 0.01)
    return reverb(out, 0.6, 0.2, 6000)


def metal_hit(var):
    L = 0.6
    x = mix(click(0.003, 6000), metal_clang(rng.uniform(500, 900), 0.12) * 0.5, length=int(SR * L))
    return reverb(x, 0.3, 0.15, 7000)


def metal_crack(var):
    L = 0.9
    x = mix(click(0.004, 5000), metal_clang(rng.uniform(200, 320), 0.25) * 0.6, sweep_sine(130, 70, 0.2, 0.05) * 0.4, length=int(SR * L))
    return reverb(x, 0.4, 0.15, 6000)


def rubble(var):
    return reverb(mix(rubble_tail(0.5, 16, 600, 3500, 0.08, 0.6), sweep_sine(120, 70, 0.08, 0.02) * 0.3), 0.25, 0.1)


def wood_land(var):
    return reverb(wood_knock(rng.uniform(220, 380), 0.05) * 0.8, 0.2, 0.1)


def glass_land(var):
    return reverb(grains(0.3, 10, lambda: tinkle(), gain_fn=lambda a: 0.5 * np.exp(-a / 0.1)), 0.2, 0.15, 8000)


def metal_land(var):
    return reverb(mix(click(0.003, 5000) * 0.6, metal_clang(rng.uniform(400, 800), 0.1) * 0.6), 0.2, 0.12)


# ---------------------------------------------------------------------------------------------------- corruption / collapse
def bitcrush(x, bits=5, hold=6):
    y = np.repeat(x[::hold], hold)[: len(x)]
    q = 2 ** bits
    return np.round(y * q) / q


def square(f, sec):
    return np.sign(np.sin(2 * np.pi * np.cumsum(np.full(int(SR * sec), f) if np.isscalar(f) else f) / SR))


def corrupt_break(var):
    L = 1.2
    out = np.zeros(int(SR * L))
    # data burst: crushed noise + stuttered buffer repeats
    burst = bitcrush(bp(noise(0.12), 300, 8000) * env_exp(0.12, 0.05), 4, 8)
    for k in range(5):
        place(out, burst * (0.9 ** k), k * 0.045)
    # descending glitch arpeggio
    notes = [1760, 1318, 988, 740, 554, 415]
    for i, f in enumerate(notes):
        tone = square(f * (1 + 0.01 * var), 0.05) * env_exp(0.05, 0.03) * 0.25
        place(out, bitcrush(tone, 3, 4), 0.06 + i * 0.05)
    # low "dropout" thump
    place(out, sweep_sine(200, 40, 0.3, 0.08) * 0.6, 0)
    # evaporating digital hiss
    hiss = bitcrush(hp(noise(0.8), 4000), 3, 3) * env_exp(0.8, 0.25, 0.05) * 0.15
    place(out, hiss, 0.2)
    return reverb(out, 0.35, 0.15, 6000)


def corrupt_repair(var):
    x = corrupt_break(var)
    x = x[::-1].copy()
    return fade_tail(x, 0.05)


def collapse_warn(var):
    L = 1.0
    out = np.zeros(int(SR * L))
    for i in range(3):
        tone = mix(square(440, 0.12) * 0.2, np.sin(2 * np.pi * 660 * T(0.12)) * 0.4) * env_exp(0.12, 0.08, 0.005)
        place(out, bitcrush(tone, 5, 2), i * 0.18)
    place(out, sweep_sine(90, 50, 0.9, 0.4) * 0.35, 0)
    return reverb(out, 0.4, 0.2)


def collapse_rumble(var):
    L = 3.0
    rum = lp(noise(L), 160) * env_exp(L, 0.9, 0.12) * 2.2
    crumble = rubble_tail(L - 0.3, 120, 500, 3500, 0.7, 0.35)
    thumps = np.zeros(int(SR * L))
    for _ in range(5):
        place(thumps, sweep_sine(90, 40, 0.4, 0.1) * 0.5, rng.uniform(0.1, 1.6))
    return reverb(mix(rum, place(np.zeros(int(SR * L)), crumble, 0.1), thumps), 0.8, 0.25, 2500)


def creak(var):
    L = 1.1
    tt = T(L)
    f = 70 + 25 * np.sin(2 * np.pi * 0.9 * tt) + 8 * rng.standard_normal()
    saw = 2 * ((np.cumsum(f) / SR) % 1.0) - 1
    x = bp(saw, 150, 1400) * np.clip(env_exp(L, 0.6, 0.25), 0, 1) * 0.6
    x = mix(x, rubble_tail(L, 18, 900, 4000, 0.4, 0.2))
    return reverb(x, 0.5, 0.2, 3000)


# ---------------------------------------------------------------------------------------------------- explosions
def explosion(size=1.0, metal=False, var=0):
    L = 1.6 + size * 1.2
    out = np.zeros(int(SR * L))
    place(out, click(0.006, 3000) * 2.0, 0)
    place(out, sat(sweep_sine(140 * (1.2 - 0.2 * size), 34, 1.2, 0.22 * size + 0.1) * 1.6, 2.5) * 0.9, 0)
    blast = lp(noise(1.2), 900 + 600 * size) * env_exp(1.2, 0.18 * size + 0.06, 0.003) * 1.4
    place(out, sat(blast, 2.0), 0)
    place(out, bp(noise(0.25), 1500, 9000) * env_exp(0.25, 0.04) * 0.6, 0)
    place(out, rubble_tail(L - 0.4, int(60 * size), 600, 4000, 0.4 * size, 0.3), 0.15)
    if metal:
        place(out, metal_clang(rng.uniform(260, 340), 0.25) * 0.35, 0.005)
    out = reverb(out, 0.9 + 0.4 * size, 0.28, 2500)
    return sat(out, 1.3)


def exp_far(var):
    x = explosion(1.2, False, var)
    x = lp(x, 500)
    return reverb(x, 1.6, 0.5, 900)


# ---------------------------------------------------------------------------------------------------- weapons
def mech_click(f0=2500, L=0.03):
    return mix(click(0.002, 6000) * 0.7, modal([f0, f0 * 1.7, f0 * 3.1], [0.01, 0.008, 0.005], [0.5, 0.3, 0.2], L))


def gunshot(kind, var):
    # kind: smg (light, bright, short), ar (balanced), lmg (heavy, low, long)
    P = {"smg": (900, 160, 0.06, 0.18, 0.35, 0.45), "ar": (700, 120, 0.09, 0.28, 0.6, 0.6), "lmg": (520, 80, 0.13, 0.42, 0.9, 0.75)}[kind]
    crack_f, body_f, body_dec, tail_dec, room, low = P
    L = 0.25 + tail_dec * 3
    out = np.zeros(int(SR * L))
    place(out, click(0.003, 4000) * 2.2, 0)
    place(out, bp(noise(0.08), crack_f, 7000) * env_exp(0.08, 0.012 + 0.004 * var) * 1.6, 0)
    place(out, sat(sweep_sine(body_f * 1.8, body_f, 0.3, body_dec) * low * 1.8, 2.0), 0)
    place(out, lp(noise(0.5), 1400) * env_exp(0.5, body_dec * 1.2, 0.001) * 0.9, 0)
    place(out, mech_click(rng.uniform(1800, 3200)) * 0.5, 0.012)
    out = sat(out, 1.6)
    out = reverb(out, room, 0.22, 3000)
    return out


def mag_out(var):
    return reverb(mix(mech_click(2200, 0.05), place(np.zeros(int(SR * 0.25)), mech_click(1500, 0.06) * 0.6, 0.06), length=int(SR * 0.3)), 0.2, 0.1)


def mag_in(var):
    x = np.zeros(int(SR * 0.35))
    place(x, mech_click(1700, 0.05) * 0.7, 0)
    place(x, mix(mech_click(2600, 0.04), sweep_sine(180, 120, 0.05, 0.015) * 0.5), 0.09)
    return reverb(x, 0.2, 0.1)


def bolt(var):
    x = np.zeros(int(SR * 0.4))
    place(x, mech_click(2000, 0.04), 0)
    place(x, bp(noise(0.06), 1500, 6000) * env_exp(0.06, 0.02) * 0.3, 0.02)
    place(x, mix(mech_click(2800, 0.05) * 1.2, sweep_sine(220, 140, 0.05, 0.015) * 0.5), 0.13)
    return reverb(x, 0.2, 0.1)


def empty(var):
    return reverb(mech_click(3200, 0.03) * 0.8, 0.15, 0.08)


def equip(var):
    x = np.zeros(int(SR * 0.35))
    place(x, bp(noise(0.12), 800, 5000) * env_exp(0.12, 0.04, 0.01) * 0.3, 0)
    place(x, mech_click(2400, 0.04), 0.1)
    return reverb(x, 0.2, 0.1)


# ---------------------------------------------------------------------------------------------------- movement
def step(surface, var):
    L = 0.3
    if surface == "stone":
        x = mix(sweep_sine(110, 80, 0.05, 0.015) * 0.5, bp(noise(0.06), 300, 3500) * env_exp(0.06, 0.012) * 0.6, rubble_tail(0.12, 3, 1500, 5000, 0.03, 0.15), length=int(SR * L))
    if surface == "concrete":
        x = mix(sweep_sine(100, 75, 0.05, 0.015) * 0.5, bp(noise(0.08), 400, 5000) * env_exp(0.08, 0.018) * 0.55, length=int(SR * L))
    if surface == "wood":
        x = mix(wood_knock(rng.uniform(140, 220), 0.035) * 0.7, bp(noise(0.05), 500, 3000) * env_exp(0.05, 0.01) * 0.3, length=int(SR * L))
    if surface == "metal":
        x = mix(metal_clang(rng.uniform(280, 420), 0.06) * 0.35, sweep_sine(120, 90, 0.04, 0.012) * 0.4, click(0.002, 5000) * 0.4, length=int(SR * L))
    return reverb(x * 0.7, 0.2, 0.1)


def slide(var):
    L = 0.7
    tt = T(L)
    x = bp(noise(L), 600, 5000) * np.clip(env_exp(L, 0.35, 0.04), 0, 1) * (0.8 + 0.2 * np.sin(2 * np.pi * 13 * tt))
    x = mix(x, sweep_sine(120, 80, 0.1, 0.03) * 0.4, rubble_tail(L, 10, 1500, 5000, 0.3, 0.12))
    return reverb(x * 0.7, 0.25, 0.1)


def land(var):
    return reverb(mix(sweep_sine(120, 50, 0.2, 0.05) * 0.9, bp(noise(0.12), 200, 3000) * env_exp(0.12, 0.03) * 0.6, rubble_tail(0.2, 5, 1200, 4000, 0.05, 0.15)), 0.25, 0.1)


def whoosh(L=0.35, f0=500, f1=2500):
    tt = T(L)
    sh = np.sin(np.pi * np.clip(tt / L, 0, 1)) ** 2
    x = bp(noise(L), f0, f1) * sh
    return x


def jump(var):
    return reverb(mix(whoosh(0.25, 400, 2200) * 0.5, bp(noise(0.06), 200, 2000) * env_exp(0.06, 0.015) * 0.4), 0.2, 0.08)


def grapple_fire(var):
    L = 0.5
    x = np.zeros(int(SR * L))
    place(x, mech_click(2600, 0.04), 0)
    tt = T(0.4)
    zip_ = bp(noise(0.4), 1500, 7000) * (0.5 + 0.5 * np.sign(np.sin(2 * np.pi * (60 + 140 * tt) * tt))) * env_exp(0.4, 0.2, 0.01) * 0.4
    place(x, zip_, 0.01)
    place(x, whoosh(0.3, 600, 3000) * 0.3, 0)
    return reverb(x, 0.25, 0.1)


def grapple_attach(var):
    return reverb(mix(click(0.003, 4000), metal_clang(rng.uniform(600, 900), 0.08) * 0.5, sweep_sine(150, 90, 0.08, 0.02) * 0.4), 0.25, 0.12)


# ---------------------------------------------------------------------------------------------------- abilities
def shockwave(var):
    L = 1.2
    x = mix(sat(sweep_sine(90, 35, 0.8, 0.25) * 1.5, 2), whoosh(0.6, 200, 1800) * 0.7, bp(noise(0.3), 100, 900) * env_exp(0.3, 0.1) * 0.6, length=int(SR * L))
    return reverb(x, 0.6, 0.25, 2000)


def rampage(var):
    L = 1.3
    tt = T(L)
    f = 55 + 40 * (tt / L)
    saw = 2 * ((np.cumsum(f) / SR) % 1.0) - 1
    roar = lp(saw, 900) * np.clip(env_exp(L, 0.8, 0.08), 0, 1) * 0.6
    x = mix(sat(roar, 3) * 0.6, sweep_sine(80, 45, 0.5, 0.2) * 0.8, whoosh(0.8, 200, 1500) * 0.5)
    return reverb(x, 0.5, 0.2)


def jumppad(var):
    L = 0.6
    tt = T(L)
    f = 180 + 900 * (tt / L) ** 0.6
    tone = np.sin(2 * np.pi * np.cumsum(f) / SR) * env_exp(L, 0.25, 0.005)
    return reverb(mix(tone * 0.5, sweep_sine(120, 60, 0.15, 0.04) * 0.6, whoosh(0.4, 500, 3000) * 0.4), 0.3, 0.12)


def det_beep(var):
    L = 0.25
    tone = np.sin(2 * np.pi * 1760 * T(0.08)) * env_exp(0.08, 0.05, 0.002)
    x = np.zeros(int(SR * L))
    place(x, tone * 0.6, 0)
    place(x, np.sin(2 * np.pi * 2349 * T(0.08)) * env_exp(0.08, 0.05, 0.002) * 0.5, 0.09)
    return x


def pulse(var):
    L = 1.0
    tt = T(L)
    ping = np.sin(2 * np.pi * 1200 * tt) * np.exp(-tt / 0.25) * 0.5 + np.sin(2 * np.pi * 1800 * tt) * np.exp(-tt / 0.15) * 0.2
    return reverb(ping, 0.6, 0.3, 6000)


def zap(var):
    L = 0.5
    x = grains(L, 50, lambda: hp(noise(0.004), 2000) * env_exp(0.004, 0.001), gain_fn=lambda a: np.exp(-a / 0.15))
    tt = T(L)
    hum = np.sign(np.sin(2 * np.pi * 120 * tt)) * np.exp(-tt / 0.12) * 0.15
    return reverb(mix(x, bp(hum, 200, 4000)), 0.25, 0.12)


def place_snd(var):
    return reverb(mix(mech_click(1800, 0.04), sweep_sine(160, 100, 0.06, 0.02) * 0.4), 0.2, 0.1)


def throw(var):
    return reverb(whoosh(0.3, 500, 3000) * 0.6, 0.2, 0.1)


# ---------------------------------------------------------------------------------------------------- objectives / UI
def chime(notes, step_s=0.08, dec=0.35, vol=0.4):
    L = step_s * len(notes) + dec * 3
    x = np.zeros(int(SR * L))
    for i, f in enumerate(notes):
        t = T(dec * 3)
        tone = (np.sin(2 * np.pi * f * t) + 0.3 * np.sin(2 * np.pi * f * 2 * t) + 0.1 * np.sin(2 * np.pi * f * 3.01 * t)) * env_exp(dec * 3, dec, 0.004)
        place(x, tone * vol, i * step_s)
    return x


def vault_open(var):
    L = 2.2
    x = np.zeros(int(SR * L))
    for i in range(3):
        place(x, mix(mech_click(900, 0.08) * 1.2, sweep_sine(110, 70, 0.15, 0.05) * 0.6), i * 0.18)
    tt = T(1.0)
    grind = bp(noise(1.0), 150, 1200) * (0.6 + 0.4 * np.sin(2 * np.pi * 7 * tt)) * np.clip(env_exp(1.0, 0.5, 0.1), 0, 1) * 0.4
    place(x, grind, 0.5)
    place(x, sweep_sine(70, 40, 0.6, 0.2) * 0.9, 1.4)
    place(x, chime([523, 659, 784]), 1.45)
    return reverb(x, 0.6, 0.22)


def core_pickup(var):
    return reverb(chime([660, 880, 1109, 1319], 0.06, 0.25, 0.35), 0.4, 0.2, 7000)


def uplink_contest(var):
    L = 1.2
    x = np.zeros(int(SR * L))
    for i in range(4):
        tone = mix(np.sin(2 * np.pi * 880 * T(0.1)), square(440, 0.1) * 0.15) * env_exp(0.1, 0.06, 0.004)
        place(x, tone * 0.45, i * 0.25)
        place(x, np.sin(2 * np.pi * 660 * T(0.1)) * env_exp(0.1, 0.06, 0.004) * 0.35, i * 0.25 + 0.12)
    return reverb(x, 0.3, 0.15)


def collapse_alert(var):
    L = 2.0
    tt = T(L)
    f = 300 + 120 * np.sin(2 * np.pi * 1.0 * tt)
    siren = (np.sin(2 * np.pi * np.cumsum(f) / SR) + 0.25 * square(f, L)) * np.clip(env_exp(L, 1.2, 0.1), 0, 1)
    return reverb(mix(siren * 0.35, sweep_sine(80, 40, 1.5, 0.6) * 0.5), 0.6, 0.25, 3000)


def ui_select(var):
    return chime([1320 + 60 * var], 0.0, 0.04, 0.35)


def ui_confirm(var):
    return chime([880, 1320], 0.06, 0.08, 0.35)


def ui_error(var):
    L = 0.3
    x = np.zeros(int(SR * L))
    for i in range(2):
        tone = square(180, 0.08) * env_exp(0.08, 0.05, 0.003) * 0.25
        place(x, bp(tone, 150, 2500), i * 0.11)
    return x


def ui_notify(var):
    return chime([988, 1319], 0.1, 0.18, 0.3)


def hit_body(var):
    return mix(click(0.002, 5000) * 0.5, np.sin(2 * np.pi * 2100 * T(0.06)) * env_exp(0.06, 0.018, 0.001) * 0.5, length=int(SR * 0.12))


def hit_head(var):
    return reverb(mix(click(0.002, 6000) * 0.6, modal([3200, 4870, 7100], [0.08, 0.05, 0.03], [0.6, 0.3, 0.15], 0.25)), 0.2, 0.1, 9000)


def kill(var):
    x = np.zeros(int(SR * 0.7))
    place(x, sweep_sine(160, 70, 0.15, 0.04) * 0.6, 0)
    place(x, chime([1568, 2093], 0.07, 0.12, 0.35), 0.0)
    return reverb(x, 0.3, 0.15, 8000)


# ---------------------------------------------------------------------------------------------------- bank
# id: (fn, variants, volume, group, rollOffMin, maxDist, voices)
BANK = {
    "dfx_stone_break": (stone_break, 3, 0.9, "destruction", 14, 320, 4),
    "dfx_stone_hit": (stone_hit, 3, 0.55, "destruction", 6, 140, 6),
    "dfx_stone_crack": (stone_crack, 2, 0.75, "destruction", 10, 220, 3),
    "dfx_concrete_break": (concrete_break, 3, 0.9, "destruction", 14, 320, 4),
    "dfx_concrete_hit": (concrete_hit, 3, 0.55, "destruction", 6, 140, 6),
    "dfx_concrete_crack": (concrete_crack, 2, 0.75, "destruction", 10, 220, 3),
    "dfx_wood_break": (wood_break, 3, 0.85, "destruction", 12, 280, 4),
    "dfx_wood_hit": (wood_hit, 3, 0.55, "destruction", 6, 140, 6),
    "dfx_wood_crack": (wood_crack, 2, 0.7, "destruction", 10, 200, 3),
    "dfx_glass_break": (glass_break, 3, 0.8, "destruction", 10, 260, 4),
    "dfx_glass_hit": (glass_hit, 3, 0.5, "destruction", 6, 120, 6),
    "dfx_glass_crack": (glass_crack, 2, 0.6, "destruction", 8, 180, 3),
    "dfx_metal_break": (metal_break, 3, 0.85, "destruction", 14, 320, 4),
    "dfx_metal_hit": (metal_hit, 3, 0.5, "destruction", 6, 160, 6),
    "dfx_metal_crack": (metal_crack, 2, 0.7, "destruction", 10, 220, 3),
    "dfx_rubble": (rubble, 3, 0.45, "destruction", 6, 120, 4),
    "dfx_wood_land": (wood_land, 3, 0.45, "destruction", 6, 120, 4),
    "dfx_glass_land": (glass_land, 3, 0.4, "destruction", 6, 100, 4),
    "dfx_metal_land": (metal_land, 3, 0.45, "destruction", 6, 120, 4),
    "dfx_corrupt_break": (corrupt_break, 2, 0.75, "destruction", 12, 260, 4),
    "dfx_corrupt_repair": (corrupt_repair, 2, 0.6, "destruction", 12, 220, 4),
    "dfx_collapse_warn": (collapse_warn, 1, 0.7, "destruction", 20, 400, 2),
    "dfx_collapse_rumble": (collapse_rumble, 2, 0.9, "destruction", 20, 450, 3),
    "dfx_creak": (creak, 2, 0.6, "destruction", 12, 260, 2),
    "exp_grenade": (lambda v: explosion(0.8, False, v), 3, 1.0, "explosion", 18, 450, 6),
    "exp_rpg": (lambda v: explosion(1.25, False, v), 3, 1.0, "explosion", 22, 500, 6),
    "exp_mine": (lambda v: explosion(0.9, True, v), 2, 1.0, "explosion", 18, 450, 4),
    "exp_far": (exp_far, 2, 0.8, "explosion", 60, 900, 4),
    "wpn_smg_fire": (lambda v: gunshot("smg", v), 4, 0.55, "weapons", 12, 450, 8),
    "wpn_ar_fire": (lambda v: gunshot("ar", v), 4, 0.6, "weapons", 14, 500, 8),
    "wpn_lmg_fire": (lambda v: gunshot("lmg", v), 4, 0.65, "weapons", 16, 550, 8),
    "wpn_mag_out": (mag_out, 2, 0.5, "weapons", 4, 60, 2),
    "wpn_mag_in": (mag_in, 2, 0.55, "weapons", 4, 60, 2),
    "wpn_bolt": (bolt, 2, 0.55, "weapons", 4, 60, 2),
    "wpn_empty": (empty, 1, 0.5, "weapons", 4, 40, 2),
    "wpn_equip": (equip, 1, 0.45, "weapons", 4, 40, 2),
    "move_step_stone": (lambda v: step("stone", v), 4, 0.35, "movement", 4, 60, 4),
    "move_step_concrete": (lambda v: step("concrete", v), 4, 0.35, "movement", 4, 60, 4),
    "move_step_wood": (lambda v: step("wood", v), 4, 0.35, "movement", 4, 60, 4),
    "move_step_metal": (lambda v: step("metal", v), 4, 0.35, "movement", 4, 60, 4),
    "move_slide": (slide, 2, 0.5, "movement", 6, 90, 2),
    "move_land": (land, 3, 0.55, "movement", 6, 90, 2),
    "move_jump": (jump, 2, 0.4, "movement", 4, 60, 2),
    "move_grapple_fire": (grapple_fire, 2, 0.55, "movement", 8, 140, 2),
    "move_grapple_attach": (grapple_attach, 2, 0.55, "movement", 8, 140, 2),
    "ab_shockwave": (shockwave, 2, 0.85, "abilities", 16, 300, 3),
    "ab_rampage": (rampage, 1, 0.8, "abilities", 16, 300, 2),
    "ab_jumppad": (jumppad, 2, 0.65, "abilities", 10, 200, 3),
    "ab_det_beep": (det_beep, 1, 0.5, "abilities", 8, 120, 4),
    "ab_pulse": (pulse, 1, 0.55, "abilities", 12, 220, 3),
    "ab_zap": (zap, 2, 0.6, "abilities", 10, 180, 3),
    "ab_place": (place_snd, 2, 0.5, "abilities", 6, 90, 3),
    "ab_throw": (throw, 2, 0.45, "abilities", 6, 90, 3),
    "obj_vault_open": (vault_open, 1, 0.8, "objectives", 20, 400, 2),
    "obj_core_pickup": (core_pickup, 1, 0.6, "objectives", 12, 300, 2),
    "obj_uplink_contest": (uplink_contest, 1, 0.6, "objectives", 20, 400, 2),
    "obj_collapse_alert": (collapse_alert, 1, 0.6, "objectives", 1000, 2000, 1),
    "ui_select": (ui_select, 2, 0.35, "ui", 1, 50, 3),
    "ui_confirm": (ui_confirm, 1, 0.4, "ui", 1, 50, 2),
    "ui_error": (ui_error, 1, 0.4, "ui", 1, 50, 2),
    "ui_notify": (ui_notify, 1, 0.4, "ui", 1, 50, 2),
    "hit_body": (hit_body, 2, 0.6, "ui", 1, 50, 4),
    "hit_head": (hit_head, 2, 0.65, "ui", 1, 50, 4),
    "kill": (kill, 1, 0.7, "ui", 1, 50, 2),
}


def write_wav(path, x):
    x = np.clip(x, -1, 1)
    data = (x * 32767).astype("<i2").tobytes()
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(data)
    return hashlib.sha256(open(path, "rb").read()).hexdigest()


def main():
    global rng
    manifest = []
    bank_lua = []
    for idx, (sid, (fn, nvar, vol, grp, rmin, mx, voices)) in enumerate(BANK.items()):
        files = []
        length = 0
        for v in range(nvar):
            seed = 1000 + idx * 16 + v
            rng = np.random.default_rng(seed)
            x = fn(v)
            x = fade_tail(norm(x, 0.89), 0.04)
            name = f"{sid}_{v + 1}.wav"
            sha = write_wav(os.path.join(WAV, name), x)
            files.append(name)
            length = max(length, len(x) / SR)
            manifest.append({"id": sid, "file": name, "seed": seed, "generator": fn.__name__ if hasattr(fn, "__name__") else "lambda", "seconds": round(len(x) / SR, 3), "sha256": sha,
                             "source": "original procedural synthesis (tools/audio/dfx_synth.py)", "licence": "original work made for WORLD.EXE; no third-party material"})
        bank_lua.append(f'\t{sid} = {{ files = {{ {", ".join(json.dumps(f) for f in files)} }}, vol = {vol}, group = "{grp}", rmin = {rmin}, max = {mx}, voices = {voices}, len = {round(length, 2)} }},')
    json.dump(manifest, open(os.path.join(OUT, "manifest.json"), "w"), indent=1)
    lua = "--!strict\n-- SfxBank (GENERATED by tools/audio/dfx_synth.py - do not edit by hand). Original procedural sounds, local audition only.\nreturn {\n" + "\n".join(bank_lua) + "\n} :: { [string]: any }\n"
    dst = os.path.join(REPO, "src", "StarterPlayer", "StarterPlayerScripts", "WORLD_EXE", "CoreRound", "DFX", "SfxBank.luau")
    open(dst, "w", encoding="utf-8", newline="\n").write(lua)
    print(len(manifest), "files ->", WAV)


if __name__ == "__main__":
    main()
