"""Synthesizes Bloom Survivors' sound effects as small WAV files (no third-party audio).

Writes survivors/content/files/bloomsurvivors/sfx/*.wav and the matching Slate sound
definitions in survivors/content/assets/bloomsurvivors/sounds/*.json.
Run: python tools/gen_sounds_survivors.py
"""

import json
import math
import random
import struct
import wave
from pathlib import Path

RATE = 44100
ROOT = Path(__file__).resolve().parent.parent / "survivors" / "content"
SFX_DIR = ROOT / "files" / "bloomsurvivors" / "sfx"
DEF_DIR = ROOT / "assets" / "bloomsurvivors" / "sounds"

rng = random.Random(1337)


def env(t, attack, decay):
    """Linear attack, exponential decay."""
    if t < attack:
        return t / attack
    return math.exp(-(t - attack) / decay)


def tone(freq_fn, duration, attack, decay, shape="sine", gain=1.0):
    out = []
    phase = 0.0
    for i in range(int(duration * RATE)):
        t = i / RATE
        phase += 2 * math.pi * freq_fn(t) / RATE
        if shape == "sine":
            s = math.sin(phase)
        elif shape == "tri":
            s = 2 / math.pi * math.asin(math.sin(phase))
        else:  # soft square
            s = math.tanh(3 * math.sin(phase))
        out.append(s * env(t, attack, decay) * gain)
    return out


def noise(duration, attack, decay, gain=1.0, lowpass=1.0):
    out = []
    last = 0.0
    for i in range(int(duration * RATE)):
        t = i / RATE
        last += lowpass * (rng.uniform(-1, 1) - last)
        out.append(last * env(t, attack, decay) * gain)
    return out


def mix(*tracks, offsets=None):
    offsets = offsets or [0] * len(tracks)
    length = max(int(o * RATE) + len(tr) for tr, o in zip(tracks, offsets))
    out = [0.0] * length
    for tr, o in zip(tracks, offsets):
        start = int(o * RATE)
        for i, s in enumerate(tr):
            out[start + i] += s
    return out


def fade_tail(samples, ms=8):
    n = min(len(samples), int(RATE * ms / 1000))
    for i in range(n):
        samples[-1 - i] *= i / n
    return samples


def write(name, samples, peak=0.8, volume=1.0):
    samples = fade_tail(list(samples))
    top = max(1e-6, max(abs(s) for s in samples))
    scale = peak / top
    SFX_DIR.mkdir(parents=True, exist_ok=True)
    DEF_DIR.mkdir(parents=True, exist_ok=True)
    with wave.open(str(SFX_DIR / f"{name}.wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(b"".join(struct.pack("<h", int(max(-1, min(1, s * scale)) * 32767)) for s in samples))
    definition = {"file": f"sfx/{name}.wav", "volume": volume, "pitch": 1.0, "pitch_variance": 0.04}
    (DEF_DIR / f"{name}.json").write_text(json.dumps(definition, indent=4) + "\n")
    print(f"wrote {name}.wav ({len(samples) / RATE:.2f}s)")


# Enemy hit: a short muted thud (plays constantly, so very quiet)
write("hit", mix(
    tone(lambda t: 220 - 900 * t, 0.06, 0.001, 0.02, "tri"),
    noise(0.04, 0.001, 0.01, gain=0.4, lowpass=0.3),
), peak=0.5, volume=0.25)

# Enemy defeated: a soft pop
write("kill", tone(lambda t: 420 + 1800 * t, 0.08, 0.003, 0.025), peak=0.5, volume=0.3)

# Lumen pickup: tiny high chirp
write("pickup", tone(lambda t: 1400 + 1400 * t, 0.05, 0.002, 0.015, "tri"), peak=0.45, volume=0.25)

# Level up: a rising major arpeggio
notes = [392.0, 493.88, 587.33, 783.99]
write("levelup", mix(
    *[tone(lambda t, f=f: f, 0.35, 0.004, 0.14, "tri") for f in notes],
    offsets=[0, 0.06, 0.12, 0.18],
), volume=0.7)

# Achievement: bright arpeggio with a shimmer
notes = [523.25, 659.25, 783.99, 1046.5]
write("achievement", mix(
    *[tone(lambda t, f=f: f, 0.5, 0.005, 0.18, "tri") for f in notes],
    tone(lambda t: 2093 * (1 + 0.003 * math.sin(40 * t)), 0.6, 0.02, 0.2, gain=0.25),
    offsets=[0, 0.07, 0.14, 0.21, 0.21],
), volume=0.7)

# GPU drop chest: a sparkly ascending run
write("chest", mix(
    *[tone(lambda t, f=f: f, 0.25, 0.003, 0.09, "sine") for f in [659.25, 783.99, 987.77, 1318.5, 1567.98]],
    noise(0.5, 0.05, 0.2, gain=0.15, lowpass=0.9),
    offsets=[0, 0.05, 0.1, 0.15, 0.2, 0],
), volume=0.7)

# Player hurt: a low buzzy drop
write("hurt", tone(lambda t: 180 - 120 * t, 0.18, 0.002, 0.07, "square", gain=0.7), peak=0.6, volume=0.5)

# Boss horn: two long detuned notes
write("boss", mix(
    tone(lambda t: 110, 1.2, 0.08, 0.6, "square", gain=0.5),
    tone(lambda t: 111.5, 1.2, 0.08, 0.6, "square", gain=0.5),
    tone(lambda t: 82.4, 1.2, 0.3, 0.6, "tri", gain=0.6),
), volume=0.6)

# Shockwave / pulse: a filtered noise swell
pulse = []
last = 0.0
duration = 0.35
for i in range(int(duration * RATE)):
    t = i / RATE
    cutoff = 0.4 * (1 - t / duration) + 0.03
    last += cutoff * (rng.uniform(-1, 1) - last)
    pulse.append(last * math.exp(-t * 9))
write("pulse", pulse, peak=0.6, volume=0.45)

# Ray tracing zap
write("zap", mix(
    tone(lambda t: 1800 - 3000 * t, 0.12, 0.001, 0.04, "square", gain=0.4),
    noise(0.1, 0.001, 0.03, gain=0.3, lowpass=0.8),
), peak=0.5, volume=0.3)

# Flare throw: airy swish
write("flare", noise(0.12, 0.01, 0.04, lowpass=0.5), peak=0.4, volume=0.2)

# UI click
write("click", mix(
    tone(lambda t: 2200 - 8000 * t, 0.03, 0.0005, 0.006, "square", gain=0.5),
    noise(0.02, 0.0005, 0.004, gain=0.3),
), peak=0.5, volume=0.6)

# Game over: sad descending notes
write("gameover", mix(
    *[tone(lambda t, f=f: f, 0.5, 0.01, 0.25, "tri") for f in [392.0, 349.23, 311.13, 261.63]],
    offsets=[0, 0.25, 0.5, 0.75],
), volume=0.7)

# Win: a fanfare
write("win", mix(
    *[tone(lambda t, f=f: f, 0.6, 0.01, 0.3, "square", gain=0.4) for f in [523.25, 523.25, 523.25, 698.46]],
    tone(lambda t: 1046.5, 1.0, 0.05, 0.5, "tri", gain=0.4),
    offsets=[0, 0.15, 0.3, 0.45, 0.45],
), volume=0.7)
