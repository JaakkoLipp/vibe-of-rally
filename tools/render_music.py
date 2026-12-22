#!/usr/bin/env python3
"""Renders the music and the ambience of the game into data/audio. Everything is synthesised here.

    python3 tools/render_music.py [picture dir]

With a picture dir it also draws a waveform and spectrogram of every file and prints the numbers
(levels, octave balance, loop seams, chords, drum onsets). Needs numpy, and Pillow for the pictures.
All loops are made circularly: notes wrap past the end into the start, and filters and reverb are
FFT based, so the seam is just another sample.
"""
import os
import sys
import wave

import numpy as np

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
OUT = os.path.join(ROOT, "data", "audio")
MUSIC_RATE = 22050
NAMES = ["C", "Db", "D", "Eb", "E", "F", "Gb", "G", "Ab", "A", "Bb", "B"]


def hz(name):
    """'A4' = 440."""
    midi = 12 * (int(name[-1]) + 1) + NAMES.index(name[:-1])
    return 440.0 * 2.0 ** ((midi - 69) / 12.0)


def midi_of(name):
    return 12 * (int(name[-1]) + 1) + NAMES.index(name[:-1])


# --- Building blocks ---------------------------------------------------------------------------------

def place(buf, at, sig, gain=1.0):
    """Adds sig at sample `at`, wrapping round the end."""
    idx = (int(round(at)) + np.arange(len(sig))) % len(buf)
    np.add.at(buf, idx, sig * gain)


def env(n, rate, attack, release, decay=0.0):
    t = np.arange(n) / rate
    e = np.minimum(1.0, t / max(attack, 1e-4))
    e *= np.clip((n / rate - t) / max(release, 1e-4), 0.0, 1.0)
    # Sine shaped edges, so no corner clicks.
    e = np.sin(e * np.pi / 2.0) ** 2
    if decay > 0.0:
        e *= np.exp(-t / decay)
    return e


def shape(buf, rate, gain_of_hz, circular=True):
    """Filters by multiplying the spectrum."""
    n = len(buf) if circular else len(buf) + rate
    spec = np.fft.rfft(buf, n)
    f = np.fft.rfftfreq(n, 1.0 / rate)
    return np.fft.irfft(spec * gain_of_hz(f), n)[:len(buf)]


def lowpass(buf, rate, cut, order=2, circular=True):
    return shape(buf, rate, lambda f: 1.0 / np.sqrt(1.0 + (f / cut) ** (2 * order)), circular)


def highpass(buf, rate, cut, order=2, circular=True):
    return shape(buf, rate, lambda f: (f / cut) ** order / np.sqrt(1.0 + (f / cut) ** (2 * order)), circular)


def reverb(buf, rate, seconds, cut, seed, circular=True):
    """Decaying noise as the impulse response. Returns the wet part only."""
    rng = np.random.default_rng(seed)
    m = int(seconds * rate)
    t = np.arange(m) / rate
    ir = rng.standard_normal(m) * np.exp(-t * 6.9 / seconds) * np.minimum(1.0, t / 0.02)
    ir = lowpass(ir, rate, cut, 1, False)
    ir /= np.sqrt(np.sum(ir ** 2))
    n = len(buf) if circular else len(buf) + m
    return np.fft.irfft(np.fft.rfft(buf, n) * np.fft.rfft(ir, n), n)[:len(buf)]


def additive(freq, n, rate, amps, phases, vibrato=0.0, vib_hz=5.0):
    """Sum of harmonics 1.. of freq with the given strengths."""
    t = np.arange(n) / rate
    base = 2.0 * np.pi * freq * t
    if vibrato > 0.0:
        base += vibrato * freq / vib_hz * np.sin(2.0 * np.pi * vib_hz * t) * np.minimum(1.0, t / 0.4)
    out = np.zeros(n)
    for k, a in enumerate(amps, 1):
        if k * freq > rate * 0.45:
            break
        out += a * np.sin(k * base + phases[k - 1])
    return out


def rms(x):
    return float(np.sqrt(np.mean(x ** 2)))


def db(x):
    return 20.0 * np.log10(max(x, 1e-9))


def level(buf, target_db, ceiling=0.70):
    """Sets the RMS and rounds off whatever would pass the ceiling (-3 dBFS)."""
    buf = buf - np.mean(buf)
    buf = buf * (10.0 ** (target_db / 20.0) / rms(buf))
    knee = ceiling * 0.7
    over = np.abs(buf) > knee
    room = ceiling - knee
    buf[over] = np.sign(buf[over]) * (knee + room * np.tanh((np.abs(buf[over]) - knee) / room))
    return buf


def save(name, buf, rate):
    path = os.path.join(OUT, name + ".wav")
    data = (np.clip(buf, -1.0, 1.0) * 32767.0).round().astype("<i2")
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(rate)
        w.writeframes(data.tobytes())


# --- Instruments --------------------------------------------------------------------------------------

def pad_note(freq, seconds, rate, rng):
    """Three slightly detuned soft saws with slow edges."""
    n = int(seconds * rate)
    out = np.zeros(n)
    k = np.arange(1, 25)
    amps = 1.0 / k / (1.0 + (k * freq / 1100.0) ** 2)
    for cents in (-8.0, 0.0, 7.0):
        f = freq * 2.0 ** (cents / 1200.0)
        out += additive(f, n, rate, amps, rng.uniform(0, 2 * np.pi, len(k)), 0.0015, 0.7 + cents * 0.02)
    return out / 3.0 * env(n, rate, 0.35, 0.55)


def bass_note(freq, seconds, rate):
    n = int(seconds * rate)
    out = additive(freq, n, rate, [1.0, 0.45, 0.16, 0.07], [0.0, 0.0, 0.0, 0.0])
    return out * env(n, rate, 0.012, 0.09, 1.6)


def pluck(freq, rate):
    n = int(0.55 * rate)
    t = np.arange(n) / rate
    out = np.zeros(n)
    for k in range(1, 9):
        if k * freq > 5500:
            break
        # The upper harmonics die first.
        out += np.sin(2 * np.pi * k * freq * t) / k ** 1.4 * np.exp(-t * (7.0 + 5.0 * k))
    return out * env(n, rate, 0.006, 0.1)


def lead_note(freq, seconds, rate):
    n = int((seconds + 0.12) * rate)
    out = additive(freq, n, rate, [1.0, 0.12, 0.18, 0.03, 0.05], [0.0] * 5, 0.006, 5.2)
    return out * env(n, rate, 0.04, 0.16, 2.5)


def brass(freq, seconds, rate, rng, bright=2200.0):
    """Detuned saws that open up during the attack."""
    n = int((seconds + 0.15) * rate)
    t = np.arange(n) / rate
    open_up = 0.35 + 0.65 * np.minimum(1.0, t / 0.09) * (0.75 + 0.25 * np.exp(-t * 2.0))
    out = np.zeros(n)
    for cents in (-6.0, 5.0):
        f = freq * 2.0 ** (cents / 1200.0)
        for k in range(1, 30):
            if k * f > 7000:
                break
            a = 1.0 / k / (1.0 + (k * f / bright) ** 2)
            out += a * open_up ** (k * 0.35) * np.sin(2 * np.pi * k * f * t + rng.uniform(0, 6.28))
    return out * 0.5 * env(n, rate, 0.025, 0.18)


def kick(rate):
    n = int(0.3 * rate)
    t = np.arange(n) / rate
    phase = 2 * np.pi * (48.0 * t + 55.0 * 0.035 * (1.0 - np.exp(-t / 0.035)))
    return np.sin(phase) * np.exp(-t / 0.11) * env(n, rate, 0.003, 0.05)


def snare(rate, rng):
    n = int(0.28 * rate)
    t = np.arange(n) / rate
    noise = rng.standard_normal(n)
    noise = highpass(lowpass(noise, rate, 4500.0, 2, False), rate, 900.0, 2, False)
    return (noise * np.exp(-t / 0.07) * 0.8 + np.sin(2 * np.pi * 190.0 * t) * np.exp(-t / 0.05) * 0.5) \
        * env(n, rate, 0.002, 0.05)


def hat(rate, rng, seconds=0.06):
    n = int(seconds * rate)
    t = np.arange(n) / rate
    noise = rng.standard_normal(n)
    noise = highpass(lowpass(noise, rate, 8000.0, 2, False), rate, 5500.0, 3, False)
    return noise * np.exp(-t / (seconds * 0.3)) * env(n, rate, 0.002, seconds * 0.4)


# --- Menu ---------------------------------------------------------------------------------------------

BPM = 96.0
# (chord name, bass, voicing). Three blocks of eight bars: A, B, A with the lead.
A = [
    ("Fmaj9", "F2", ["A3", "C4", "E4", "G4"]),
    ("G6", "G2", ["B3", "D4", "E4", "G4"]),
    ("Em7", "E2", ["B3", "D4", "E4", "G4"]),
    ("Am9", "A2", ["B3", "C4", "E4", "G4"]),
    ("Dm9", "D2", ["A3", "C4", "E4", "F4"]),
    ("G9sus4", "G2", ["A3", "C4", "D4", "F4"]),
    ("Cmaj9", "C2", ["G3", "B3", "D4", "E4"]),
    ("Cadd9/E", "E2", ["G3", "C4", "D4", "E4"]),
]
B = [
    ("Bbmaj7#11", "Bb1", ["A3", "D4", "E4", "A4"]),
    ("Am7", "A1", ["A3", "C4", "E4", "G4"]),
    ("Gm9", "G2", ["A3", "Bb3", "D4", "F4"]),
    ("C9sus4", "C2", ["G3", "Bb3", "D4", "F4"]),
    ("Fmaj9", "F2", ["A3", "C4", "E4", "G4"]),
    ("Fm6", "F2", ["Ab3", "C4", "D4", "F4"]),
    ("Em7", "E2", ["G3", "B3", "D4", "E4"]),
    ("Am7", "A1", ["G3", "A3", "C4", "E4"]),
]
LAST = ("G7sus4", "G2", ["G3", "C4", "D4", "F4"])
MENU_BARS = A + B + A[:7] + [LAST]
# The lead: (bar from 0, beat, beats, note). Starts half way through.
LEAD = [
    (12, 0.0, 1.5, "A4"), (12, 1.5, 0.5, "C5"), (12, 2.0, 2.0, "E5"),
    (13, 0.0, 1.5, "D5"), (13, 1.5, 0.5, "C5"), (13, 2.0, 2.0, "Ab4"),
    (14, 0.0, 1.0, "G4"), (14, 1.0, 1.0, "B4"), (14, 2.0, 2.0, "D5"),
    (15, 0.0, 3.0, "C5"),
    (16, 0.5, 0.5, "E5"), (16, 1.0, 1.0, "G5"), (16, 2.0, 2.0, "E5"),
    (17, 0.0, 1.5, "D5"), (17, 1.5, 0.5, "B4"), (17, 2.0, 2.0, "D5"),
    (18, 0.5, 0.5, "B4"), (18, 1.0, 1.0, "D5"), (18, 2.0, 2.0, "G4"),
    (19, 0.0, 1.0, "B4"), (19, 1.0, 3.0, "C5"),
    (20, 0.0, 1.5, "F5"), (20, 1.5, 0.5, "E5"), (20, 2.0, 2.0, "C5"),
    (21, 0.0, 1.5, "D5"), (21, 1.5, 0.5, "C5"), (21, 2.0, 2.0, "A4"),
    (22, 0.0, 1.0, "B4"), (22, 1.0, 1.0, "D5"), (22, 2.0, 2.0, "E5"),
    (23, 0.0, 2.0, "D5"), (23, 2.0, 1.5, "C5"),
]


def menu(stems=None):
    rate = MUSIC_RATE
    beat = 60.0 / BPM * rate
    n = int(round(len(MENU_BARS) * 4 * beat))
    rng = np.random.default_rng(11)
    pad, bass, arp, lead, drums = (np.zeros(n) for _ in range(5))
    k, s, h = kick(rate), snare(rate, rng), [hat(rate, rng) for _ in range(4)]
    for bar, (_, root, voicing) in enumerate(MENU_BARS):
        start = bar * 4 * beat
        for note in voicing:
            # Starts a little early and rings into the next bar: the chords melt into each other.
            place(pad, start - 0.12 * rate, pad_note(hz(note), 4 * beat / rate + 0.45, rate, rng))
        f = hz(root)
        # Root on one, a pickup, the root again on three, the fifth or octave into the next bar.
        place(bass, start, bass_note(f, 1.4 * beat / rate, rate))
        place(bass, start + 1.5 * beat, bass_note(f, 0.45 * beat / rate, rate), 0.7)
        place(bass, start + 2.0 * beat, bass_note(f, 1.4 * beat / rate, rate), 0.85)
        place(bass, start + 3.5 * beat, bass_note(f * (1.5 if f < 80 else 1.0), 0.45 * beat / rate, rate), 0.6)
        tones = [hz(v) * 2.0 for v in voicing]
        tones.append(tones[0] * 2.0)
        order = [0, 2, 1, 3, 2, 4, 3, 1] if bar % 2 == 0 else [0, 1, 2, 3, 4, 3, 2, 1]
        for i in range(8):
            accent = 1.0 if i % 2 == 0 else 0.65
            place(arp, start + i * 0.5 * beat, pluck(tones[order[i]], rate), accent)
        for b in (0.0, 2.0):
            place(drums, start + b * beat, k, 1.0 if b == 0 else 0.8)
        if bar % 4 == 3:
            place(drums, start + 3.5 * beat, k, 0.45)
        for b in (1.0, 3.0):
            place(drums, start + b * beat, s, 0.32)
        for i in range(8):
            place(drums, start + i * 0.5 * beat, h[i % 4], 0.07 if i % 2 == 0 else 0.11)
    for bar, at, beats, note in LEAD:
        place(lead, (bar * 4 + at) * beat, lead_note(hz(note), beats * beat / rate, rate))

    pad = highpass(lowpass(pad, rate, 2600.0), rate, 140.0)
    # The pads breathe with the kick.
    t = (np.arange(n) / beat) % 2.0 * beat / rate
    pad *= 1.0 - 0.22 * np.exp(-t / 0.16) * np.minimum(1.0, t / 0.012)
    bass = lowpass(bass, rate, 500.0)
    arp = lowpass(arp, rate, 3800.0)
    # Dotted-eighth echoes on the arpeggio and lead.
    for buf in (arp, lead):
        dry = buf.copy()
        for rep, g in ((1, 0.32), (2, 0.14), (3, 0.06)):
            buf += np.roll(dry, int(round(rep * 0.75 * beat))) * g
    parts = {"pad": pad * 0.27, "bass": bass * 0.33, "arp": arp * 0.46, "lead": lead * 0.34, "drums": drums * 0.8}
    dry = sum(parts.values())
    send = parts["pad"] * 0.6 + parts["arp"] + parts["lead"] + highpass(parts["drums"], rate, 700.0) * 0.4
    mix = dry + reverb(send, rate, 2.4, 3500.0, 5) * 0.32
    mix = highpass(lowpass(mix, rate, 8500.0), rate, 38.0)
    if stems is not None:
        stems.update(parts)
    return level(mix, -20.0), rate


# --- Podium -------------------------------------------------------------------------------------------

PODIUM_BPM = 112.0
# (bar, beat, beats, chord name, bass, voicing)
PODIUM = [
    (0, 0, 4, "C", "C2", ["G3", "C4", "E4"]),
    (1, 0, 4, "F/C", "C2", ["A3", "C4", "F4"]),
    (2, 0, 2, "Am7", "A1", ["G3", "C4", "E4"]),
    (2, 2, 2, "G/B", "B1", ["G3", "D4", "G4"]),
    (3, 0, 2, "C", "C2", ["G3", "E4", "G4"]),
    (3, 2, 2, "Fmaj7", "F2", ["A3", "C4", "E4"]),
    (4, 0, 2, "Dm7", "D2", ["A3", "C4", "F4"]),
    (4, 2, 2, "G7sus4", "G2", ["C4", "D4", "F4"]),
    (5, 0, 6, "Cadd9", "C2", ["G3", "C4", "D4", "E4", "G4"]),
]
FANFARE = [
    (0, 0.0, 0.33, "G4"), (0, 0.333, 0.33, "G4"), (0, 0.667, 0.33, "G4"), (0, 1.0, 1.5, "C5"),
    (0, 2.5, 0.5, "G4"), (0, 3.0, 1.0, "E5"),
    (1, 0.0, 2.0, "F5"), (1, 2.0, 1.0, "E5"), (1, 3.0, 1.0, "C5"),
    (2, 0.0, 1.5, "E5"), (2, 1.5, 0.5, "C5"), (2, 2.0, 2.0, "D5"),
    (3, 0.0, 1.0, "E5"), (3, 1.0, 1.0, "G5"), (3, 2.0, 2.0, "A5"),
    (4, 0.0, 1.0, "F5"), (4, 1.0, 1.0, "A5"), (4, 2.0, 2.0, "G5"),
    (5, 0.0, 0.33, "G5"), (5, 0.333, 0.33, "G5"), (5, 0.667, 0.33, "G5"), (5, 1.0, 5.0, "C6"),
]


def podium():
    rate = MUSIC_RATE
    beat = 60.0 / PODIUM_BPM * rate
    seconds = 15.0
    # Rendered with room to spare so nothing wraps, then cut with a fade.
    n = int(seconds * rate)
    rng = np.random.default_rng(23)
    chords, bass, tune, drums, shine = (np.zeros(n + rate * 4) for _ in range(5))
    for bar, at, beats, _, root, voicing in PODIUM:
        start = (bar * 4 + at) * beat + 0.05 * rate
        length = beats * beat / rate
        for note in voicing:
            place(chords, start, brass(hz(note), length, rate, rng, 1400.0))
        f = hz(root)
        for i in range(int(beats)):
            if bar < 5 or i == 0:
                place(bass, start + i * beat, bass_note(f * 2, (0.9 if bar < 5 else 4.0) * beat / rate, rate))
        for i, note in enumerate(voicing + [voicing[0]]):
            if bar in (1, 3, 5):
                place(shine, start + i * 0.25 * beat, pluck(hz(note) * 4, rate))
    for bar, at, beats, note in FANFARE:
        start = (bar * 4 + at) * beat + 0.05 * rate
        place(tune, start, brass(hz(note), beats * beat / rate * 0.95, rate, rng, 2600.0))
    k, s = kick(rate), snare(rate, rng)
    cym = highpass(lowpass(rng.standard_normal(int(2.5 * rate)), rate, 8000.0, 2, False), rate, 3500.0, 2, False)
    cym *= np.exp(-np.arange(len(cym)) / rate / 0.7) * env(len(cym), rate, 0.006, 0.4)
    for bar in range(5):
        start = bar * 4 * beat + 0.05 * rate
        for b in range(4):
            place(drums, start + b * beat, k, 0.9 if b % 2 == 0 else 0.5)
        for b in (1, 3):
            place(drums, start + b * beat, s, 0.45)
    for i in range(12):
        place(drums, (19 + i / 12.0) * beat + 0.05 * rate, s, 0.1 + 0.03 * i)
    for at, g in ((0.0, 0.14), (12.0, 0.1), (20.0, 0.14), (21.0, 0.18)):
        place(drums, at * beat + 0.05 * rate, cym, g)
    place(drums, 21 * beat + 0.05 * rate, k, 1.1)
    mix = chords * 0.2 + tune * 0.42 + bass * 0.3 + drums * 0.5 + shine * 0.12
    mix += reverb(chords * 0.2 + tune * 0.4 + shine * 0.2, rate, 2.2, 4000.0, 9, False) * 0.3
    mix = highpass(lowpass(mix, rate, 8500.0, 2, False), rate, 40.0, 2, False)[:n]
    fade = int(2.0 * rate)
    mix[-fade:] *= np.cos(np.linspace(0, np.pi / 2, fade)) ** 2
    mix[:64] *= np.linspace(0, 1, 64)
    mix = level(mix, -19.0)
    mix[-32:] *= np.linspace(1, 0, 32)
    return mix, rate


# --- Ambience -----------------------------------------------------------------------------------------

def slow(n, rng, cycles, depth):
    """A wandering gain around 1 that closes on itself."""
    x = np.arange(n) / n
    out = np.zeros(n)
    for c in cycles:
        out += np.sin(2 * np.pi * (c * x + rng.uniform())) / len(cycles)
    return np.maximum(0.0, 1.0 + depth * out * 1.6)


def wind():
    rate = 16000
    n = 8 * rate
    rng = np.random.default_rng(31)
    low = shape(rng.standard_normal(n), rate, lambda f: (f / 90) ** 2 / (1 + (f / 90) ** 2) / (1 + (f / 320) ** 2))
    high = shape(rng.standard_normal(n), rate, lambda f: np.exp(-0.5 * (np.log2(np.maximum(f, 1) / 650) / 0.6) ** 2))
    out = low / rms(low) * slow(n, rng, (1, 3, 5), 0.35) + high / rms(high) * 0.32 * slow(n, rng, (2, 3, 7), 0.6)
    return level(out, -24.0), rate


def chirp(rate, seconds, f0, f1, curve=1.0, trill=0.0, trill_hz=40.0):
    n = int(seconds * rate)
    x = np.linspace(0, 1, n)
    f = f0 + (f1 - f0) * x ** curve + trill * np.sin(2 * np.pi * trill_hz * x * seconds)
    ph = 2 * np.pi * np.cumsum(f) / rate
    return (np.sin(ph) + 0.12 * np.sin(2 * ph) * (2 * f.max() < rate * 0.45)) * np.sin(np.pi * x) ** 1.5


def birds(seed):
    rate = 22050
    n = 9 * rate
    rng = np.random.default_rng(seed)
    out = np.zeros(n)

    def whistler():
        f = rng.uniform(2600, 3600)
        t, parts = 0.0, []
        for i in range(rng.integers(3, 6)):
            d = rng.uniform(0.09, 0.17)
            step = rng.choice([1.0, 1.19, 0.84])
            parts.append((t, chirp(rate, d, f * step, f * step * rng.uniform(1.15, 1.45), 0.6)))
            t += d + rng.uniform(0.05, 0.11)
        return parts

    def cheeper():
        f = rng.uniform(4200, 5600)
        return [(i * 0.13, chirp(rate, 0.055, f * 1.2, f * 0.72, 0.5)) for i in range(rng.integers(3, 8))]

    def triller():
        f = rng.uniform(3400, 4600)
        return [(0.0, chirp(rate, 0.6, f, f * 0.9, 1.0, 500.0, rng.uniform(22, 34))),
                (0.68, chirp(rate, 0.12, f * 1.3, f * 0.8))]

    def two_note():
        f = rng.uniform(2300, 2900)
        return [(0.0, chirp(rate, 0.22, f * 1.3, f * 1.25)), (0.3, chirp(rate, 0.3, f * 1.02, f, 1.0, 60.0, 18.0))]

    kinds = [whistler, cheeper, triller, two_note]
    t = rng.uniform(0.0, 0.6)
    i = int(rng.integers(4))
    while t < 9.0:
        near = rng.uniform(0.3, 1.0)
        for at, sig in kinds[i % 4]():
            place(out, (t + at) * rate, sig, near)
        t += rng.uniform(0.9, 2.1)
        i += int(rng.integers(1, 4))
    out += reverb(out, rate, 0.9, 5000.0, seed + 1) * 0.3
    out = highpass(out, rate, 1500.0, 3)
    return level(out, -27.0), rate


def sea():
    rate = 16000
    n = 12 * rate
    rng = np.random.default_rng(41)
    t = np.arange(n) / rate
    body = shape(rng.standard_normal(n), rate, lambda f: (f / 60) ** 2 / (1 + (f / 60) ** 2) / (1 + (f / 500) ** 2))
    foam = shape(rng.standard_normal(n), rate, lambda f: (f / 900) ** 2 / (1 + (f / 900) ** 2) / (1 + (f / 4500) ** 4))
    swell, crest = np.zeros(n), np.zeros(n)
    # Waves of different size: a slow rise, a break, a long hiss back down the shingle.
    for at, size in ((1.0, 1.0), (5.4, 0.7), (8.9, 0.85)):
        d = (t - at + 6.0) % 12.0 - 6.0
        swell += size * np.exp(-np.where(d < 0, (d / 1.3) ** 2, (d / 1.9) ** 2))
        after = d - 0.4
        crest += size * np.where(after < 0, np.exp(-(after / 0.45) ** 2), np.exp(-after / 1.1))
    out = body / rms(body) * (0.3 + swell) + foam / rms(foam) * (0.04 + 0.5 * crest)
    return level(out, -23.0), rate


VOWELS = {"a": (730, 1090, 2440), "e": (530, 1840, 2480), "o": (570, 840, 2410), "u": (440, 1020, 2240),
          "i": (390, 1990, 2550), "A": (850, 1220, 2800)}


def voice(rate, f0, f1, seconds, vowel, rng, attack=0.04, release=0.09):
    """One syllable: a buzz through three formants, additive, the pitch gliding from f0 to f1."""
    n = int(seconds * rate)
    x = np.linspace(0, 1, n)
    f = f0 * (f1 / f0) ** x * (1.0 + 0.025 * np.sin(2 * np.pi * (rng.uniform(4, 7) * x * seconds + rng.uniform())))
    ph = 2 * np.pi * np.cumsum(f) / rate
    mid = (f0 + f1) / 2
    out = np.zeros(n)
    for k in range(1, int(3600 / mid)):
        h = k * mid
        a = sum(g / (1 + ((h - c) / w) ** 2) for c, w, g in zip(VOWELS[vowel], (110, 150, 220), (1.0, 0.6, 0.25)))
        out += (a + 0.02) / k ** 0.5 * np.sin(k * ph + rng.uniform(0, 6.28))
    return out * env(n, rate, attack, release)


def crowd():
    rate = 16000
    n = 8 * rate
    rng = np.random.default_rng(51)
    out = np.zeros(n)
    for person in range(30):
        base = rng.uniform(105, 190) if person % 5 < 3 else rng.uniform(190, 300)
        loud = rng.uniform(0.25, 1.0) ** 1.5
        t = rng.uniform(0, 8)
        end = t + 8.0
        while t < end:
            # A phrase of a few syllables, then a breath.
            for _ in range(rng.integers(2, 9)):
                d = rng.uniform(0.09, 0.26)
                f = base * rng.uniform(0.85, 1.25)
                place(out, t * rate, voice(rate, f, f * rng.uniform(0.85, 1.15), d,
                                           "aeoui"[rng.integers(5)], rng), loud)
                t += d * rng.uniform(0.85, 1.1)
            t += rng.uniform(0.25, 1.4)
    out /= rms(out)
    air = shape(rng.standard_normal(n), rate, lambda f: (f / 300) ** 3 / (1 + (f / 300) ** 3) / (1 + (f / 1400) ** 3))
    out += air / rms(air) * 0.25
    out += reverb(out, rate, 0.7, 2500.0, 52) * 0.7
    out = highpass(lowpass(out, rate, 3200.0, 3), rate, 220.0, 3)
    return level(out * slow(n, rng, (1, 2, 5), 0.38), -23.0), rate


def cheer():
    rate = 22050
    seconds = 4.0
    n = int(seconds * rate)
    rng = np.random.default_rng(61)
    out = np.zeros(n + 3 * rate)
    for person in range(46):
        base = rng.uniform(180, 300) if person % 2 == 0 else rng.uniform(300, 520)
        t = abs(rng.normal(0.12, 0.25))
        d = rng.uniform(0.7, 2.4)
        sig = voice(rate, base * rng.uniform(0.75, 0.95), base * rng.uniform(1.0, 1.2), d,
                    "aAeoa"[rng.integers(5)], rng, rng.uniform(0.08, 0.35), d * 0.5)
        place(out, t * rate, sig, rng.uniform(0.3, 1.0))
    out /= rms(out[:int(2.5 * rate)])
    claps = np.zeros_like(out)
    for person in range(28):
        t = rng.uniform(0.1, 0.6)
        gap = rng.uniform(0.17, 0.3)
        tone = rng.uniform(900, 2300)
        m = int(0.03 * rate)
        while t < 3.4:
            c = shape(rng.standard_normal(m), rate, lambda f: 1 / (1 + ((f - tone) / 600) ** 2), False)
            place(claps, t * rate, c * np.exp(-np.arange(m) / rate / 0.006), rng.uniform(0.4, 1.0))
            t += gap * rng.uniform(0.9, 1.12)
    out += claps / rms(claps[:int(2.5 * rate)]) * 0.55
    for at, f in ((0.35, 2300.0), (1.3, 2650.0)):
        place(out, at * rate, chirp(rate, 0.5, f, f * 1.25, 0.4, 60.0, 12.0), 0.5)
    out += reverb(out, rate, 0.9, 3500.0, 62, False) * 0.6
    out = highpass(lowpass(out, rate, 6000.0, 2, False), rate, 200.0, 2, False)[:n]
    t = np.arange(n) / rate
    out *= np.minimum(1.0, t / 0.12) * np.clip((seconds - t) / 1.8, 0, 1) ** 1.5
    return level(out, -19.0), rate


# --- Checking -----------------------------------------------------------------------------------------

def picture(name, buf, rate, path, fmax=None, seconds=None):
    from PIL import Image, ImageDraw
    x = buf if seconds is None else buf[int(seconds[0] * rate):int(seconds[1] * rate)]
    w, hw, hs = 1200, 150, 450
    img = Image.new("RGB", (w + 50, hw + hs + 30), (12, 12, 16))
    d = ImageDraw.Draw(img)
    for i in range(w):
        part = x[i * len(x) // w:(i + 1) * len(x) // w]
        d.line([(50 + i, hw / 2 - part.max() * hw / 2), (50 + i, hw / 2 - part.min() * hw / 2)], (120, 220, 190))
    size = 1024
    win = np.hanning(size)
    pad = np.pad(x, (size // 2, size))
    cols = np.array([np.abs(np.fft.rfft(pad[int(i * len(x) / w):][:size] * win)) for i in range(w)]).T
    top = fmax or rate / 2
    rows = np.linspace(top, 0, hs) / (rate / 2) * (cols.shape[0] - 1)
    image = 20 * np.log10(cols[rows.astype(int)] / (size / 4) + 1e-9)
    v = np.clip((image + 90) / 70, 0, 1)
    rgb = np.stack([np.clip(v * 2.2, 0, 1), np.clip(v * 2 - 0.7, 0, 1),
                    np.clip(v * 3 - 2.2, 0, 1) + 0.35 * np.clip(1 - np.abs(v - 0.3) * 3, 0, 1)], -1)
    img.paste(Image.fromarray((np.clip(rgb, 0, 1) * 255).astype(np.uint8)), (50, hw))
    for f in range(0, int(top) + 1, 1000 if top > 4000 else 500):
        y = hw + hs - f / top * hs
        d.line([(44, y), (50, y)], (200, 200, 200))
        d.text((4, y - 6), "%dHz" % f, (200, 200, 200))
    t0 = 0 if seconds is None else seconds[0]
    for i in range(11):
        d.text((50 + i * (w - 20) / 10, hw + hs + 10), "%.1fs" % (t0 + i * len(x) / rate / 10), (200, 200, 200))
    d.text((56, 4), name, (255, 255, 255))
    img.save(path)


def numbers(name, buf, rate):
    spec = np.abs(np.fft.rfft(buf)) ** 2
    f = np.fft.rfftfreq(len(buf), 1.0 / rate)
    total = spec.sum()
    bands = []
    low = 31.25
    while low < rate / 2:
        share = spec[(f >= low) & (f < low * 2)].sum() / total
        bands.append("%d:%.0f" % (low, 10 * np.log10(share + 1e-9)))
        low *= 2
    steps = np.abs(np.diff(buf))
    seam = abs(buf[0] - buf[-1])
    print("%-8s %6.2f s %5d Hz %7d B  peak %5.1f dBFS  rms %5.1f dBFS  seam %.4f (99.5%% step %.4f)" % (
        name, len(buf) / rate, rate, len(buf) * 2 + 44, db(np.abs(buf).max()), db(rms(buf)), seam,
        np.percentile(steps, 99.5)))
    print("         dB of total per octave from: " + " ".join(bands))


def harmony():
    print("\nmenu, %.0f bpm: chord, bass | voicing (semitones above the bass) | movement of each voice" % BPM)
    before = None
    for bar, (name, root, voicing) in enumerate(MENU_BARS + [MENU_BARS[0]]):
        above = [(midi_of(v) - midi_of(root)) % 12 for v in voicing]
        moves = "" if before is None else " ".join("%+d" % (midi_of(a) - midi_of(b)) for a, b in zip(voicing, before))
        print("%2d %-10s %-3s | %-16s %-14s | %s" % (bar % len(MENU_BARS) + 1, name, root, " ".join(voicing),
                                                   above, moves))
        before = voicing
    # Lead notes held a beat or longer that are neither in the chord nor a 9th, 11th or 13th of it.
    for bar, at, beats, note in LEAD:
        name, root, voicing = MENU_BARS[bar]
        chord = {midi_of(v) % 12 for v in voicing} | {midi_of(root) % 12}
        if beats >= 1.0 and midi_of(note) % 12 not in chord:
            print("   lead %s in bar %d is %d semitones above the %s bass" % (
                note, bar + 1, (midi_of(note) - midi_of(root)) % 12, name))
    print("podium: " + " ".join(p[3] for p in PODIUM))


def onsets(stems, rate):
    """Where the drum hits actually start, against the eighth note grid."""
    x = np.abs(stems["drums"])
    step = 60.0 / BPM / 2 * rate
    worst = 0.0
    total = int(round(len(x) / step))
    for i in range(1, total):
        centre = int(round(i * step))
        part = x[centre - int(0.03 * rate):centre + int(0.03 * rate)]
        quiet = part[:int(0.02 * rate)].max()
        first = np.argmax(part > max(quiet * 1.5, part.max() * 0.2))
        worst = max(worst, abs(first - int(0.03 * rate)) / rate * 1000)
    print("drum onsets against %d eighth notes: worst offset %.1f ms" % (total, worst))


def main():
    pictures = sys.argv[1] if len(sys.argv) > 1 else None
    os.makedirs(OUT, exist_ok=True)
    stems = {}
    made = {"menu": menu(stems), "podium": podium(), "wind": wind(), "birds_a": birds(71), "birds_b": birds(83),
            "sea": sea(), "crowd": crowd(), "cheer": cheer()}
    for name, (buf, rate) in made.items():
        save(name, buf, rate)
    if pictures is None:
        return
    os.makedirs(pictures, exist_ok=True)
    for name, (buf, rate) in made.items():
        numbers(name, buf, rate)
        picture(name, buf, rate, os.path.join(pictures, name + ".png"))
    buf, rate = made["menu"]
    picture("menu bars 13-16", buf, rate, os.path.join(pictures, "menu_detail.png"), 3000, (30.0, 40.0))
    # The end of the loop followed by its start.
    joined = np.concatenate([buf[-rate:], buf[:rate]])
    picture("menu seam (centre)", joined, rate, os.path.join(pictures, "menu_seam.png"))
    buf, rate = made["birds_a"]
    picture("birds_a, 3 s", buf, rate, os.path.join(pictures, "birds_detail.png"), 8000, (0.0, 3.0))
    onsets(stems, MUSIC_RATE)
    print("stems rms: " + " ".join("%s %.1f" % (k, db(rms(v))) for k, v in stems.items()))
    harmony()


if __name__ == "__main__":
    main()
