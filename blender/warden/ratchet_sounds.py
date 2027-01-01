"""Ratchet's own sounds, made from nothing: struck steel, a jet, a saw and a turbine.

    python blender/warden/ratchet_sounds.py OUT_DIR     (needs numpy)

Writes ratchet_voice.wav, every take one after another with silence between, and ratchet_voice.json: for each clip its
takes as { on, peak, amp, length } (seconds into the file; amp is the highest sample). KaguneVoices plays slices of the
one upload by those numbers and lays them over recordings. Steel is modal: a bank of ringing modes, struck by noise.
"""
import json
import os
import sys
import wave

import numpy as np

OUT = sys.argv[1]
SR = 48000
rng = np.random.default_rng(11)
tau = 2 * np.pi


def T(sec):
    return np.arange(int(sec * SR)) / SR


def noise(n):
    return rng.standard_normal(n)


def shape(x, lo, hi, slope=2.0):
    """Keep lo..hi Hz, with soft shoulders."""
    n = len(x)
    m = 1 << (2 * n - 1).bit_length()
    f = np.maximum(np.fft.rfftfreq(m, 1 / SR), 1)
    g = 1 / np.sqrt((1 + (lo / f) ** (2 * slope)) * (1 + (f / hi) ** (2 * slope)))
    return np.fft.irfft(np.fft.rfft(x, m) * g, m)[:n]


def sweep_noise(n, centre, width, steps=48):
    """Noise whose band moves: centre (Hz) along time, width as a share of it."""
    x = noise(n)
    out = np.zeros(n)
    hop = n / steps
    t = np.arange(n)
    for i in range(steps + 1):
        win = np.clip(1 - np.abs(t - i * hop) / hop, 0, 1)
        c = centre[min(int(i * hop), n - 1)]
        out += win * shape(x, c * (1 - width), c * (1 + width), 2.5)
    return out


def hump(t, at, rise, fall, p=2.0):
    """Up to 1 at `at`, then down."""
    return np.where(t < at, np.exp(-np.abs((at - t) / rise) ** p), np.exp(-np.abs((t - at) / fall) ** p))


def decay(t, k):
    return np.exp(-t / k)


def drive(x, much):
    return np.tanh(x * much) / np.tanh(much)


def unit(x):
    return x / (np.max(np.abs(x)) + 1e-9)


def steel(t, base, count, ring, bright, seed, spread=1.0, strike=0.0016):
    """A struck plate: modes crowd together upward, the high ones die first, each split in two that beat."""
    r = np.random.default_rng(seed)
    out = np.zeros(len(t))
    for k in range(count):
        f = base * (1 + 0.92 * k ** 1.22 * spread) * (1 + r.normal(0, 0.035))
        if f > 15000:
            break
        a = (1 / (1 + k)) ** (1.15 - bright) * r.uniform(0.5, 1)
        d = ring / (1 + 0.16 * k + (f / 5200) ** 1.5)
        for sp in (1, 1 + r.uniform(0.0012, 0.004)):
            out += a * np.sin(tau * f * sp * t + r.uniform(0, tau)) * np.exp(-t / d)
    hit = noise(len(t)) * np.exp(-t / strike)
    return unit(out) * (1 - np.exp(-t / 0.0004)) + 0.55 * shape(hit, 1400, 11000)


def boom(t, f0, f1, fall, ring):
    """A weight landing: a tone that drops, pushed until it has a body on small speakers."""
    f = f1 + (f0 - f1) * np.exp(-t / fall)
    return drive(np.sin(tau * np.cumsum(f) / SR) * np.exp(-t / ring) * (1 - np.exp(-t / 0.0015)), 2.6)


def room(x, size=0.05, wet=0.16, seed=3, dark=4200):
    r = np.random.default_rng(seed)
    n = int(size * 6 * SR)
    t = np.arange(n) / SR
    ir = shape(r.standard_normal(n) * np.exp(-t / size), 180, dark, 1.2)
    ir[: int(0.004 * SR)] = 0
    ir /= np.sqrt(np.sum(ir ** 2))
    m = 1 << (len(x) + n).bit_length()
    return x + wet * np.fft.irfft(np.fft.rfft(x, m) * np.fft.rfft(ir, m), m)[: len(x)]


def at(x, sec, n):
    out = np.zeros(n)
    i = int(sec * SR)
    k = min(len(x), n - i)
    out[i:i + k] = x[:k]
    return out


# ---------------------------------------------------------------- the takes
def cleave(v):
    """Five fangs through the air, one behind another: a heavy rush with five edges in it."""
    t = T(0.55)
    n, p = len(t), 0.2
    wind = sweep_noise(n, 190 + 420 * hump(t, p, 0.07, 0.1), 0.55) * hump(t, p, 0.085, 0.11)
    body = shape(noise(n), 60, 190) * hump(t, p - 0.01, 0.07, 0.1) * 1.1
    out = unit(wind) + 0.55 * unit(body)
    for i in range(5):
        q = p - 0.045 + 0.021 * i * (1 + 0.1 * v)
        c = (1350 + 330 * i) * (1 - 0.05 * v)
        edge = sweep_noise(n, c * (1.25 - 0.5 * np.clip((t - q) / 0.05 + 0.5, 0, 1)), 0.22, 60) * hump(t, q, 0.011, 0.017)
        out += (0.5 - 0.04 * i) * unit(edge)
    return room(drive(out, 1.3), 0.04, 0.12, 5 + v)


def jet(v, long=0.5, big=False):
    """The pipes: a cough of pressure, a torn flame, and the air after it."""
    t = T(long)
    n = len(t)
    env = (1 - np.exp(-t / 0.006)) * np.exp(-t / (long * (0.3 if big else 0.22)))
    rate = (58 if big else 74) * (1 + 0.5 * np.exp(-t / 0.05)) * (1 + 0.04 * v)
    flap = 0.62 + 0.38 * np.sign(np.sin(tau * np.cumsum(rate * (1 + 0.12 * shape(noise(n), 1, 30) / 0.04)) / SR))
    fire = drive(shape(noise(n), 110, 950, 1.4) * 2.4 * shape(flap, 1, 900), 2.2)
    hiss = shape(noise(n), 1800, 7500) * np.exp(-t / (long * 0.14))
    cough = boom(t, 190, 62 if big else 80, 0.03, 0.14 if big else 0.07)
    return room((unit(fire) * 0.9 + 0.3 * unit(hiss)) * env + 0.75 * cough, 0.07 if big else 0.045, 0.2, 9 + v)


def lock(i):
    """A fang drives home. Each of the five is a step higher, so the ear counts them."""
    t = T(0.42)
    n = len(t)
    p = 2 ** ([0, 2, 4, 7, 9][i] / 12)
    slide = sweep_noise(n, 900 + 2600 * np.clip(t / 0.05, 0, 1), 0.3) * np.where(t < 0.05, (t / 0.05) ** 2, 0)
    k = T(0.37)
    hit = 0.95 * steel(k, 232 * p, 15, 0.11, 0.35, 40, 1.1) + 0.5 * steel(k, 930 * p, 8, 0.075, 0.5, 41) + 0.8 * boom(k, 210, 96, 0.012, 0.045)
    click = shape(noise(len(k)), 2500, 9000) * np.exp(-k / 0.0025)
    second = at(0.35 * steel(T(0.2), 610 * p, 8, 0.04, 0.5, 42), 0.032, len(k))
    return room(drive(0.3 * unit(slide) + at(hit + 0.5 * unit(click) + second, 0.05, n), 1.5), 0.05, 0.14, 21)


def bite(v):
    """Steel arriving in a body: crack, drop, and the blade shuddering after."""
    t = T(0.6)
    n = len(t)
    crack = shape(noise(n), 900, 8000) * np.exp(-t / 0.005)
    crush = drive(shape(noise(n), 160, 1500, 1.3) * 3, 2) * np.exp(-t / 0.035)
    shudder = steel(t, 168 * (1 + 0.06 * v), 12, 0.16, 0.12, 60 + v, 0.9) * (0.75 + 0.25 * np.sin(tau * 31 * t))
    return room(drive(unit(crack) + 0.8 * unit(crush) + 1.25 * boom(t, 185, 52, 0.028, 0.11) + 0.42 * shudder, 1.6), 0.05, 0.14, 31 + v)


def smash(v):
    """All of it into the road."""
    t = T(1.5)
    n = len(t)
    crack = shape(noise(n), 700, 7000) * np.exp(-t / 0.009)
    crush = drive(shape(noise(n), 90, 900, 1.2) * 3, 2.5) * (np.exp(-t / 0.07) + 0.35 * np.exp(-((t - 0.11) / 0.04) ** 2))
    plate = steel(t, 96 * (1 + 0.05 * v), 18, 0.5, 0.15, 70 + v, 0.8)
    grit = np.zeros(n)
    for _ in range(46):
        q = 0.06 + rng.exponential(0.22)
        if q < 1.3:
            k = T(0.03)
            grit += at(shape(noise(len(k)), rng.uniform(700, 2500), 6000) * np.exp(-k / rng.uniform(0.002, 0.007)) * rng.uniform(0.1, 1) * np.exp(-q / 0.5), q, n)
    return room(drive(unit(crack) * 0.9 + 0.95 * unit(crush) + 1.5 * boom(t, 150, 34, 0.06, 0.34) + 0.4 * plate + 0.22 * unit(grit), 1.7), 0.16, 0.22, 33 + v, 3000)


def saw(v):
    """The wheel in something hard: teeth one by one, and the disc singing over them."""
    t = T(0.75)
    n = len(t)
    rate = (96 + 16 * v) * (1 - 0.18 * np.exp(-((t - 0.2) / 0.12) ** 2))
    ph = np.cumsum(rate) / SR
    tooth = np.exp(-((ph % 1) / 0.2)) * (0.75 + 0.25 * np.sin(tau * ph / 15))
    grind = drive(shape(noise(n), 500, 5200, 1.3) * 2.2, 1.8) * tooth
    disc = sum(a * np.sin(tau * f * (1 + 0.004 * np.sin(tau * 9 * t)) * t) for f, a in ((1180 + 60 * v, 0.5), (1913, 0.35), (2764, 0.3), (3890, 0.2))) * (0.35 + 0.65 * tooth)
    low = drive(np.sin(tau * ph) + 0.5 * np.sin(2 * tau * ph), 2) * 0.55
    env = np.clip(t / 0.03, 0, 1) * np.clip((0.75 - t) / 0.2, 0, 1)
    return room(drive(unit(grind) + 0.16 * disc + low, 1.5) * env, 0.04, 0.12, 41)


def turbine(t, rev):
    """A motor at `rev` (Hz along time): a low growl with the whine of its blades over it."""
    ph = np.cumsum(rev) / SR
    growl = sum(np.sin(tau * k * ph + k) / k ** 1.1 for k in range(1, 9))
    whine = np.sin(tau * 15 * ph) + 0.6 * np.sin(tau * 15.06 * ph) + 0.35 * np.sin(tau * 30 * ph)
    air = shape(noise(len(t)), 900, 5000) * (0.6 + 0.4 * np.sin(tau * 3 * ph))
    return unit(shape(drive(growl, 1.6), 50, 1600)) + 0.2 * whine + 0.22 * unit(air)


def spool():
    """It winds up, and holds its breath."""
    t = T(1.1)
    u = np.clip(t / 0.95, 0, 1)
    return room(turbine(t, 34 + 96 * u ** 1.7) * (0.12 + 0.88 * u ** 1.5) * np.clip((1.05 - t) / 0.08, 0, 1), 0.06, 0.12, 51)


def scream():
    """Redline: the drum let go, a roar that settles into a hard note."""
    t = T(1.9)
    rev = 128 + 30 * np.exp(-((t - 0.2) / 0.16) ** 2) - 34 * np.clip((t - 0.5) / 1.4, 0, 1)
    env = (1 - np.exp(-t / 0.03)) * np.exp(-np.clip(t - 0.35, 0, None) / 0.55)
    fire = drive(shape(noise(len(t)), 90, 1400, 1.2) * 2.6, 2.2)
    return room(drive(turbine(t, rev) + 0.8 * unit(fire) * np.exp(-t / 0.5), 1.5) * env, 0.12, 0.2, 52)


def purr(v):
    """At rest in the hand."""
    t = T(0.9)
    return turbine(t, 25 + 2 * v + 1.5 * np.sin(tau * 1.1 * t)) * np.sin(np.pi * t / 0.9) ** 1.5


def toll(v):
    """A blow taken on the flat: one deep clean note of the whole blade."""
    t = T(1.7)
    k = steel(t, (146, 131)[v], 16, 0.75, 0.22, 80 + v, 0.74)
    return room(drive(1.1 * k + 0.9 * boom(t, 170, 70, 0.02, 0.09) + 0.5 * unit(shape(noise(len(t)), 1500, 9000) * np.exp(-t / 0.004)), 1.3), 0.12, 0.2, 53 + v)


def sing():
    """The fifth tooth: all five ring at once."""
    t = T(1.5)
    out = np.zeros(len(t))
    for i, s in enumerate((0, 2, 4, 7, 9)):
        f = 464 * 2 ** (s / 12)
        d = 0.018 * i
        e = np.where(t > d, np.exp(-np.clip(t - d, 0, None) / 0.42), 0)
        out += e * (np.sin(tau * f * t) + 0.5 * np.sin(tau * f * 1.0025 * t) + 0.3 * np.sin(tau * f * 2.76 * t) * np.exp(-t / 0.12))
    return room(unit(out) * 0.8 * (1 - np.exp(-t / 0.003)) + 0.8 * boom(t, 160, 58, 0.03, 0.16), 0.2, 0.3, 55)


def pawl(v):
    """The wheel running back over its pawl, slower and slower."""
    t = T(0.6)
    n = len(t)
    out, q, gap = np.zeros(n), 0.01, 0.026
    while q < 0.5:
        out += at(steel(T(0.08), 720 * (1 - 0.5 * q) * (1 + 0.04 * v), 7, 0.018, 0.5, 90), q, n) * (1 - 1.3 * q)
        q, gap = q + gap, gap * 1.22
    return room(out, 0.04, 0.1, 57)


def grab():
    """A steel claw letting go of it, and the weight coming into a hand."""
    t = T(0.45)
    n = len(t)
    return room(drive(0.8 * steel(t, 310, 12, 0.05, 0.3, 95) + at(0.9 * steel(T(0.3), 205, 12, 0.07, 0.2, 96), 0.055, n) + at(0.9 * boom(T(0.35), 150, 74, 0.02, 0.07), 0.06, n), 1.4), 0.05, 0.14, 58)


CLIPS = {
    "raCleave": [lambda v=v: cleave(v) for v in range(4)],
    "raJet": [lambda v=v: jet(v) for v in range(4)],
    "raBlast": [lambda v=v: jet(v, 1.1, True) for v in range(2)],
    "raLock1": [lambda: lock(0)], "raLock2": [lambda: lock(1)], "raLock3": [lambda: lock(2)], "raLock4": [lambda: lock(3)], "raLock5": [lambda: lock(4)],
    "raBite": [lambda v=v: bite(v) for v in range(4)],
    "raSmash": [lambda v=v: smash(v) for v in range(2)],
    "raSaw": [lambda v=v: saw(v) for v in range(2)],
    "raSpool": [spool], "raScream": [scream],
    "raPurr": [lambda v=v: purr(v) for v in range(2)],
    "raToll": [lambda v=v: toll(v) for v in range(2)],
    "raSing": [sing],
    "raPawl": [lambda v=v: pawl(v) for v in range(2)],
    "raGrab": [grab],
}
# dB for under 150, to 600, to 2500 and over: a laptop or a phone plays next to nothing of the first
TONE = {
    "raCleave": (0, 0, 2, 4), "raJet": (-5, 1, 5, 6), "raBlast": (-4, 1, 5, 6), "raBite": (-7, 2, 8, 11), "raSmash": (-4, 5, 9, 12),
    "raSaw": (-10, 0, 5, 1), "raSpool": (-7, 2, 5, 8), "raScream": (-4, 1, 5, 6), "raPurr": (-5, 1, 6, 6), "raToll": (-3, 0, 7, 14),
    "raSing": (-7, 2, 5, 8), "raPawl": (0, 6, 0, 2), "raGrab": (-5, 1, 9, 11), "raLock": (-6, 1, 6, 9),
}


def tone(x, db, push):
    """A four-band tilt with half-octave crossings, then a gentle ceiling."""
    m = 1 << (2 * len(x) - 1).bit_length()
    f = np.log2(np.maximum(np.fft.rfftfreq(m, 1 / SR), 10))
    g = np.interp(f, np.log2([110, 200, 480, 750, 2000, 3000]), [db[0], db[1], db[1], db[2], db[2], db[3]])
    return drive(unit(np.fft.irfft(np.fft.rfft(x, m) * 10 ** (g / 20), m)[: len(x)]), push)


GAP = 0.35
track, info, clock = [np.zeros(int(GAP * SR))], {}, GAP
for name, takes in CLIPS.items():
    info[name] = []
    for make in takes:
        x = shape(tone(make(), TONE[name.rstrip("12345")], 4 if name in ("raBite", "raSmash", "raToll") else 1.6), 30, 17000, 2)
        x *= np.clip((len(x) - np.arange(len(x))) / (0.02 * SR), 0, 1)
        x = unit(x) * 0.89
        loud = np.sqrt(np.convolve(x ** 2, np.ones(480) / 480, "same"))
        on = int(np.argmax(np.abs(x) > 0.03))
        struck = name in ("raBite", "raSmash", "raToll", "raSing", "raGrab", "raJet", "raBlast") or "Lock" in name
        peak = int(np.argmax(np.abs(shape(x, 1000, 17000)))) if struck else int(np.argmax(loud))  # a blow is on time by its crack
        info[name].append([round(clock + on / SR, 3), round(clock + peak / SR, 3), 0.89, round(len(x) / SR, 3)])
        track += [x, np.zeros(int(GAP * SR))]
        clock += len(x) / SR + int(GAP * SR) / SR
pcm = (np.clip(np.concatenate(track), -1, 1) * 32767).astype("<i2")
os.makedirs(OUT, exist_ok=True)
with wave.open(os.path.join(OUT, "ratchet_voice.wav"), "wb") as f:
    f.setnchannels(1), f.setsampwidth(2), f.setframerate(SR)
    f.writeframes(pcm.tobytes())
json.dump(info, open(os.path.join(OUT, "ratchet_voice.json"), "w"), indent=0)
print("seconds", round(clock, 2))
for k, v in info.items():
    print(k, v)
