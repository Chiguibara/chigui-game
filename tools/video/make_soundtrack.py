"""Soundtrack for the store video: a cheerful 8-bit tune (I-V-vi-IV in C at
120 BPM) made with the same building blocks as the game's sound effects,
with the effects the game played while recording (build/video/<lang>/
cues.json) mixed in at their frames. Writes build/video/<lang>/audio.wav.
Usage: python3 tools/video/make_soundtrack.py <lang>
"""

import json
import struct
import subprocess
import sys
import wave
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent.parent
sys.path.insert(0, str(ROOT / "tools"))
from make_sounds import RATE, _hz, noise, tone  # noqa: E402

BPM = 120
BEAT = 60 / BPM
# I-V-vi-IV, one chord a bar: (bass root, arpeggio notes).
CHORDS = [
    ("C3", ["C4", "E4", "G4", "E4"]),
    ("G2", ["B3", "D4", "G4", "D4"]),
    ("A2", ["C4", "E4", "A4", "E4"]),
    ("F2", ["A3", "C4", "F4", "C4"]),
]
# Lead, two bars at a time (note, beats); None rests.
MELODY = [
    [("E5", 1), ("G5", 1), ("A5", 0.5), ("G5", 0.5), ("E5", 1),
     ("D5", 1), ("G5", 1), ("B5", 1), ("A5", 1)],
    [("C6", 1.5), ("A5", 0.5), ("G5", 1), ("E5", 1),
     ("F5", 1), ("E5", 0.5), ("D5", 0.5), ("C5", 2)],
]


def place(track, samples, at, vol=1.0):
    start = int(at * RATE)
    for i, s in enumerate(samples):
        j = start + i
        if j >= len(track):
            break
        track[j] += s * vol


def music(seconds):
    track = [0.0] * int(seconds * RATE)
    bars = int(seconds / (4 * BEAT)) + 1
    for bar in range(bars):
        t0 = bar * 4 * BEAT
        root, arp = CHORDS[bar % 4]
        last = t0 + 4 * BEAT > seconds - 2 * BEAT
        # Bass on every beat, octave jump on the off-beats.
        for b in range(4):
            note = _hz(root) * (2 if b % 2 else 1)
            place(track, tone(note, BEAT * 0.9, "triangle", vol=0.5,
                              release=0.08), t0 + b * BEAT)
        # Arpeggio in eighths.
        for e in range(8):
            place(track, tone(_hz(arp[e % 4]), BEAT / 2 * 0.8, "square",
                              vol=0.08, release=0.04), t0 + e * BEAT / 2)
        # Drums: kick on 1 and 3, snare on 2 and 4, hats in eighths.
        for b in range(4):
            if b % 2 == 0:
                place(track, tone(120, 0.12, "sine", vol=0.7, freq_end=45,
                                  release=0.06), t0 + b * BEAT)
            else:
                place(track, noise(0.1, vol=0.25, release=0.08),
                      t0 + b * BEAT)
        for e in range(8):
            place(track, noise(0.03, vol=0.06, release=0.02),
                  t0 + e * BEAT / 2)
        # The lead comes in after the title card's first bar.
        if bar >= 1 and not last:
            t = t0
            for name, beats in _phrase(bar):
                place(track, tone(_hz(name), beats * BEAT * 0.85, "square",
                                  vol=0.13, release=0.06, vibrato=0.004), t)
                t += beats * BEAT
    # Final chord to close on the end card.
    end = seconds - 2 * BEAT
    for name in ["C4", "E4", "G4", "C5"]:
        place(track, tone(_hz(name), 2 * BEAT, "square", vol=0.1,
                          release=0.6), end)
    place(track, tone(_hz("C3"), 2 * BEAT, "triangle", vol=0.5,
                      release=0.6), end)
    return track


def _phrase(bar):
    """The lead's notes for one bar: each two-bar phrase split in halves."""
    phrase = MELODY[(bar - 1) // 2 % 2]
    half, beats, out = (bar - 1) % 2, 0.0, []
    for name, length in phrase:
        if (beats < 4) == (half == 0):
            out.append((name, length))
        beats += length
    return out


def read_flac(path):
    wav = subprocess.run(["flac", "-d", "-c", "--silent", str(path)],
                         check=True, capture_output=True).stdout
    tmp = Path("/tmp/_cue.wav")
    tmp.write_bytes(wav)
    with wave.open(str(tmp)) as f:
        rate, width, channels = f.getframerate(), f.getsampwidth(), f.getnchannels()
        raw = f.readframes(f.getnframes())
    assert width == 2
    samples = struct.unpack(f"<{len(raw) // 2}h", raw)[::channels]
    samples = [s / 32768 for s in samples]
    if rate != RATE:
        step = rate / RATE
        samples = [samples[int(i * step)] for i in range(int(len(samples) / step))]
    return samples


def main(lang):
    folder = ROOT / "build" / "video" / lang
    data = json.loads((folder / "cues.json").read_text())
    seconds = data["frames"] / data["fps"]
    track = [s * 0.55 for s in music(seconds)]
    cache = {}
    for cue in data["cues"]:
        asset = cue["asset"]
        if asset not in cache:
            cache[asset] = read_flac(ROOT / "assets" / asset)
        place(track, cache[asset], cue["frame"] / data["fps"], vol=0.8)
    # Fade out the last half second.
    fade = int(0.5 * RATE)
    for i in range(fade):
        track[-1 - i] *= i / fade
    peak = max(1e-9, max(abs(s) for s in track))
    gain = min(1.0, 0.9 / peak)
    frames = b"".join(struct.pack("<h", int(s * gain * 32767)) for s in track)
    with wave.open(str(folder / "audio.wav"), "wb") as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(RATE)
        f.writeframes(frames)
    print(f"{lang}: {seconds:.1f}s, {len(data['cues'])} effects")


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else "es")
