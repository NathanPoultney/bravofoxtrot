"""Synthesizes the game's sound effects as small WAV files (no third-party audio).

Writes game/content/files/bravofoxtrot/sfx/*.wav and the matching Slate sound
definitions in game/content/assets/bravofoxtrot/sounds/*.json.
Run: python tools/gen_sounds.py
"""

import json
import math
import random
import struct
import wave
from pathlib import Path

RATE = 44100
ROOT = Path(__file__).resolve().parent.parent / "game" / "content"
SFX_DIR = ROOT / "files" / "bravofoxtrot" / "sfx"
DEF_DIR = ROOT / "assets" / "bravofoxtrot" / "sounds"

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


# Message pop: a soft, quick upward blip (plays a lot, so it's quiet)
write("pop", tone(lambda t: 520 + 2600 * t, 0.09, 0.004, 0.025), peak=0.55, volume=0.45)

# Snip shutter: two clicks of filtered noise, like a camera
shutter = mix(
    noise(0.05, 0.001, 0.012, lowpass=0.6),
    noise(0.07, 0.001, 0.02, lowpass=0.35),
    tone(lambda t: 1800, 0.03, 0.001, 0.006, gain=0.4),
    offsets=[0, 0.065, 0],
)
write("shutter", shutter, volume=0.8)

# Reaction blip: tiny two-note chirp
write("blip", mix(
    tone(lambda t: 880, 0.06, 0.003, 0.02, "tri"),
    tone(lambda t: 1320, 0.08, 0.003, 0.025, "tri"),
    offsets=[0, 0.045],
), volume=0.6)

# Deleted whoosh: a noise sweep that rises then falls away
whoosh = []
last = 0.0
duration = 0.42
for i in range(int(duration * RATE)):
    t = i / RATE
    cutoff = 0.05 + 0.5 * math.sin(math.pi * t / duration) ** 2
    last += cutoff * (rng.uniform(-1, 1) - last)
    whoosh.append(last * math.sin(math.pi * t / duration) ** 1.5)
write("whoosh", whoosh, peak=0.7, volume=0.7)

# Achievement: a bright little major arpeggio with a shimmer on top
notes = [523.25, 659.25, 783.99, 1046.5]
arpeggio = mix(
    *[tone(lambda t, f=f: f, 0.5, 0.005, 0.18, "tri") for f in notes],
    tone(lambda t: 2093 * (1 + 0.003 * math.sin(40 * t)), 0.6, 0.02, 0.2, gain=0.25),
    offsets=[0, 0.07, 0.14, 0.21, 0.21],
)
write("achievement", arpeggio, volume=0.8)

# UI click: very short tick
write("click", mix(
    tone(lambda t: 2200 - 8000 * t, 0.03, 0.0005, 0.006, "square", gain=0.5),
    noise(0.02, 0.0005, 0.004, gain=0.3),
), peak=0.5, volume=0.6)
