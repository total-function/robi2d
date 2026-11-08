#!/usr/bin/env python3
"""Generate the examples asset pack.

The output is deterministic: every pixel, sample, and JSON byte is built from
constants and seeded noise. Every committed asset in the pack is rebuilt here;
see assets/examples/README.md.

Run it with `make assets`. Pass `--out` to regenerate into another directory, and
pass `--preview` to write review images.
"""

from __future__ import annotations

import argparse
import json
import math
import os
import random
import shutil
import struct
import subprocess
import zlib

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
ASSET_ROOT = os.path.join(ROOT, "assets", "examples")
SAMPLE_RATE = 22050

PALETTE = [
    ("ink", (16, 16, 28)),
    ("deep", (30, 30, 48)),
    ("slate", (51, 51, 77)),
    ("stone", (85, 85, 117)),
    ("ash", (138, 138, 160)),
    ("bone", (196, 196, 208)),
    ("white", (244, 244, 248)),
    ("red", (199, 68, 74)),
    ("dark_red", (126, 40, 51)),
    ("orange", (217, 130, 59)),
    ("yellow", (236, 201, 75)),
    ("green", (90, 166, 75)),
    ("dark_green", (53, 107, 57)),
    ("blue", (74, 127, 189)),
    ("cyan", (98, 185, 196)),
    ("purple", (125, 90, 166)),
]
COLOR = {name: rgb for name, rgb in PALETTE}
def rgba(name: str, alpha: int = 255) -> tuple[int, int, int, int]:
    r, g, b = COLOR[name]
    return (r, g, b, alpha)


class Canvas:
    def __init__(self, width: int, height: int) -> None:
        self.width = width
        self.height = height
        self.pixels = bytearray(width * height * 4)

    def set(self, x: int, y: int, color: tuple[int, int, int, int]) -> None:
        if x < 0 or y < 0 or x >= self.width or y >= self.height:
            return
        index = (y * self.width + x) * 4
        self.pixels[index : index + 4] = bytes(color)

    def get(self, x: int, y: int) -> tuple[int, int, int, int]:
        index = (y * self.width + x) * 4
        return tuple(self.pixels[index : index + 4])  # type: ignore[return-value]

    def rect(self, x: int, y: int, w: int, h: int, color) -> None:
        for py in range(y, y + h):
            for px in range(x, x + w):
                self.set(px, py, color)

    def outline(self, x: int, y: int, w: int, h: int, color) -> None:
        for px in range(x, x + w):
            self.set(px, y, color)
            self.set(px, y + h - 1, color)
        for py in range(y, y + h):
            self.set(x, py, color)
            self.set(x + w - 1, py, color)

    def circle(self, cx: float, cy: float, radius: float, color) -> None:
        for py in range(self.height):
            for px in range(self.width):
                dx = px + 0.5 - cx
                dy = py + 0.5 - cy
                if dx * dx + dy * dy <= radius * radius:
                    self.set(px, py, color)

    def ring(self, cx: float, cy: float, radius: float, thickness: float, color) -> None:
        inner = max(radius - thickness, 0)
        for py in range(self.height):
            for px in range(self.width):
                dx = px + 0.5 - cx
                dy = py + 0.5 - cy
                distance = math.sqrt(dx * dx + dy * dy)
                if inner <= distance <= radius:
                    self.set(px, py, color)

    def line(self, x0: int, y0: int, x1: int, y1: int, color) -> None:
        dx = abs(x1 - x0)
        dy = -abs(y1 - y0)
        sx = 1 if x0 < x1 else -1
        sy = 1 if y0 < y1 else -1
        error = dx + dy
        while True:
            self.set(x0, y0, color)
            if x0 == x1 and y0 == y1:
                break
            doubled = 2 * error
            if doubled >= dy:
                error += dy
                x0 += sx
            if doubled <= dx:
                error += dx
                y0 += sy

    def blit(self, other: "Canvas", dx: int, dy: int) -> None:
        for y in range(other.height):
            for x in range(other.width):
                color = other.get(x, y)
                if color[3] > 0:
                    self.set(dx + x, dy + y, color)


def write_png(path: str, canvas: Canvas) -> None:
    raw = bytearray()
    stride = canvas.width * 4
    for y in range(canvas.height):
        raw.append(0)
        raw.extend(canvas.pixels[y * stride : (y + 1) * stride])

    def chunk(kind: bytes, data: bytes) -> bytes:
        return (
            struct.pack(">I", len(data))
            + kind
            + data
            + struct.pack(">I", zlib.crc32(kind + data) & 0xFFFFFFFF)
        )

    header = struct.pack(">IIBBBBB", canvas.width, canvas.height, 8, 6, 0, 0, 0)
    payload = (
        b"\x89PNG\r\n\x1a\n"
        + chunk(b"IHDR", header)
        + chunk(b"IDAT", zlib.compress(bytes(raw), 9))
        + chunk(b"IEND", b"")
    )
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "wb") as handle:
        handle.write(payload)


def write_wav(path: str, samples: list[float], sample_rate: int = 22050) -> None:
    peak = max((abs(sample) for sample in samples), default=0.0)
    if peak > 0:
        scale = 0.6 / peak
        samples = [sample * scale for sample in samples]
    pcm = bytearray()
    for sample in samples:
        value = int(max(-1.0, min(1.0, sample)) * 32767)
        pcm.extend(struct.pack("<h", value))
    data_size = len(pcm)
    header = (
        b"RIFF"
        + struct.pack("<I", 36 + data_size)
        + b"WAVEfmt "
        + struct.pack("<IHHIIHH", 16, 1, 1, sample_rate, sample_rate * 2, 2, 16)
        + b"data"
        + struct.pack("<I", data_size)
    )
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "wb") as handle:
        handle.write(header + pcm)


def square(phase: float) -> float:
    return 1.0 if math.sin(phase) >= 0 else -1.0


def synth_sfx() -> dict[str, list[float]]:
    rate = 22050
    rng = random.Random(1234)

    click: list[float] = []
    for index in range(int(rate * 0.06)):
        t = index / rate
        click.append(square(2 * math.pi * 880 * t) * math.exp(-t * 60) * 0.7)

    pickup: list[float] = []
    for index in range(int(rate * 0.12)):
        t = index / rate
        frequency = 660 + (1320 - 660) * (t / 0.12)
        pickup.append(math.sin(2 * math.pi * frequency * t) * math.exp(-t * 22))

    hit: list[float] = []
    for index in range(int(rate * 0.08)):
        t = index / rate
        noise = rng.uniform(-1, 1)
        hit.append((0.6 * square(2 * math.pi * 200 * t) + 0.4 * noise) * math.exp(-t * 45))

    explosion: list[float] = []
    low = 0.0
    for index in range(int(rate * 0.4)):
        t = index / rate
        low += (rng.uniform(-1, 1) - low) * 0.12
        explosion.append(
            (low * 0.9 + 0.3 * math.sin(2 * math.pi * 55 * t)) * math.exp(-t * 8)
        )

    build: list[float] = []
    for index in range(int(rate * 0.18)):
        t = index / rate
        frequency = 440 if t < 0.08 else 660
        envelope = min(t / 0.01, 1.0) * math.exp(-max(t - 0.08, 0) * 30)
        build.append(0.6 * square(2 * math.pi * frequency * t) * envelope)

    error: list[float] = []
    for index in range(int(rate * 0.16)):
        t = index / rate
        frequency = 330 - (330 - 165) * (t / 0.16)
        error.append(0.6 * square(2 * math.pi * frequency * t) * math.exp(-t * 12))

    return {
        "click.wav": click,
        "pickup.wav": pickup,
        "hit.wav": hit,
        "explosion.wav": explosion,
        "build.wav": build,
        "error.wav": error,
    }


def fade_edges(samples: list[float], rate: int = 22050, seconds: float = 0.01) -> list[float]:
    count = min(int(rate * seconds), len(samples) // 2)
    for index in range(count):
        gain = index / count
        samples[index] *= gain
        samples[-1 - index] *= gain
    return samples


MUSIC_STYLES = {
    "ambient": {
        "arp": 0.10,
        "bass": 0.10,
        "pad": 0.16,
        "wave": "sine",
        "arp_decay": 5.0,
        "steps": 2,
        "kick": False,
        "snare": False,
        "hat": 0.0,
        "octave": 1,
    },
    "pluck": {
        "arp": 0.14,
        "bass": 0.14,
        "pad": 0.07,
        "wave": "triangle",
        "arp_decay": 10.0,
        "steps": 2,
        "kick": False,
        "snare": False,
        "hat": 0.0,
        "octave": 1,
    },
    "pastoral": {
        "arp": 0.11,
        "bass": 0.09,
        "pad": 0.18,
        "wave": "triangle",
        "arp_decay": 6.0,
        "steps": 3,
        "kick": False,
        "snare": False,
        "hat": 0.0,
        "octave": 1,
    },
    "march": {
        "arp": 0.10,
        "bass": 0.22,
        "pad": 0.04,
        "wave": "square",
        "arp_decay": 12.0,
        "steps": 2,
        "kick": True,
        "snare": True,
        "hat": 0.025,
        "octave": 2,
    },
    "drive": {
        "arp": 0.12,
        "bass": 0.20,
        "pad": 0.04,
        "wave": "square",
        "arp_decay": 14.0,
        "steps": 2,
        "kick": True,
        "snare": False,
        "hat": 0.035,
        "octave": 2,
    },
    "rock": {
        "arp": 0.10,
        "bass": 0.24,
        "pad": 0.03,
        "wave": "saw",
        "arp_decay": 9.0,
        "steps": 2,
        "kick": True,
        "snare": True,
        "hat": 0.03,
        "octave": 1,
    },
    "chip": {
        "arp": 0.12,
        "bass": 0.16,
        "pad": 0.025,
        "wave": "square",
        "arp_decay": 26.0,
        "steps": 4,
        "kick": True,
        "snare": False,
        "hat": 0.03,
        "octave": 2,
    },
}

MUSIC_TRACKS = {
    "launcher": {
        "bpm": 90,
        "bars": 4,
        "style": "ambient",
        "seed": 11,
        "chords": [
            (110.00, [220.00, 261.63, 329.63]),
            (87.31, [174.61, 220.00, 261.63]),
            (130.81, [261.63, 329.63, 392.00]),
            (98.00, [196.00, 246.94, 293.66]),
        ],
    },
    "auto_chess": {
        "bpm": 120,
        "bars": 8,
        "style": "pluck",
        "seed": 22,
        "chords": [
            (130.81, [261.63, 329.63, 392.00]),
            (110.00, [220.00, 261.63, 329.63]),
            (87.31, [174.61, 220.00, 261.63]),
            (98.00, [196.00, 246.94, 293.66]),
        ],
    },
    "bullet_heaven": {
        "bpm": 150,
        "bars": 8,
        "style": "drive",
        "seed": 33,
        "chords": [
            (73.42, [146.83, 174.61, 220.00]),
            (58.27, [116.54, 146.83, 174.61]),
            (87.31, [174.61, 220.00, 261.63]),
            (65.41, [130.81, 164.81, 196.00]),
        ],
    },
    "trials": {
        "bpm": 128,
        "bars": 8,
        "style": "rock",
        "seed": 44,
        "chords": [
            (82.41, [164.81, 196.00, 246.94]),
            (130.81, [261.63, 329.63, 392.00]),
            (98.00, [196.00, 246.94, 293.66]),
            (73.42, [146.83, 185.00, 220.00]),
        ],
    },
    "bunnymark": {
        "bpm": 160,
        "bars": 8,
        "style": "chip",
        "seed": 55,
        "chords": [
            (98.00, [196.00, 246.94, 293.66]),
            (73.42, [146.83, 185.00, 220.00]),
            (82.41, [164.81, 196.00, 246.94]),
            (65.41, [130.81, 164.81, 196.00]),
        ],
    },
    "factory": {
        "bpm": 120,
        "bars": 8,
        "style": "drive",
        "seed": 66,
        "chords": [
            (130.81, [261.63, 329.63, 392.00]),
            (98.00, [196.00, 246.94, 293.66]),
            (110.00, [220.00, 261.63, 329.63]),
            (87.31, [174.61, 220.00, 261.63]),
        ],
    },
    "rts": {
        "bpm": 104,
        "bars": 6,
        "style": "rock",
        "seed": 77,
        "chords": [
            (73.42, [146.83, 174.61, 220.00]),
            (58.27, [116.54, 146.83, 174.61]),
            (65.41, [130.81, 164.81, 196.00]),
            (55.00, [110.00, 138.59, 164.81]),
        ],
    },
    "colony": {
        "bpm": 72,
        "bars": 4,
        "style": "pastoral",
        "seed": 88,
        "chords": [
            (73.42, [146.83, 174.61, 220.00]),
            (98.00, [196.00, 246.94, 293.66]),
            (110.00, [220.00, 261.63, 329.63]),
            (87.31, [174.61, 220.00, 261.63]),
        ],
    },
    "four_x": {
        "bpm": 96,
        "bars": 4,
        "style": "march",
        "seed": 99,
        "chords": [
            (65.41, [130.81, 155.56, 196.00]),
            (77.78, [155.56, 196.00, 233.08]),
            (87.31, [174.61, 220.00, 261.63]),
            (58.27, [116.54, 146.83, 174.61]),
        ],
    },
}

# Manifest order for the music loops. Each scene names one track.
MUSIC_PATHS = {
    "launcher": "shared/music/launcher.ogg",
    "factory": "factory/music.ogg",
    "rts": "rts/music.ogg",
    "colony": "colony/music.ogg",
    "four_x": "four_x/music.ogg",
    "bullet_heaven": "bullet_heaven/music.ogg",
    "auto_chess": "auto_chess/music.ogg",
    "trials": "trials/music.ogg",
    "bunnymark": "bunnymark/music.ogg",
}


def waveform(kind: str, phase: float) -> float:
    if kind == "sine":
        return math.sin(phase)
    if kind == "square":
        return 1.0 if math.sin(phase) >= 0 else -1.0
    if kind == "triangle":
        return 2.0 / math.pi * math.asin(math.sin(phase))
    cycle = (phase / (2 * math.pi)) % 1.0
    return 2.0 * cycle - 1.0


def add_tone(
    samples: list[float],
    rate: int,
    start: int,
    duration: float,
    frequency: float,
    amplitude: float,
    wave: str,
    decay: float,
) -> None:
    count = min(int(duration * rate), len(samples) - start)
    for index in range(count):
        t = index / rate
        attack = min(t / 0.006, 1.0)
        envelope = attack * math.exp(-t * decay)
        samples[start + index] += (
            waveform(wave, 2 * math.pi * frequency * t) * envelope * amplitude
        )


def add_pad(
    samples: list[float],
    rate: int,
    start: int,
    duration: float,
    frequencies: list[float],
    amplitude: float,
) -> None:
    count = min(int(duration * rate), len(samples) - start)
    for index in range(count):
        t = index / rate
        attack = min(t / 0.08, 1.0)
        release = min((duration - t) / 0.08, 1.0)
        value = sum(math.sin(2 * math.pi * note * t) for note in frequencies)
        samples[start + index] += value / len(frequencies) * attack * release * amplitude


def add_kick(samples: list[float], rate: int, start: int, amplitude: float) -> None:
    duration = 0.12
    count = min(int(duration * rate), len(samples) - start)
    for index in range(count):
        t = index / rate
        frequency = 115 - 70 * (t / duration)
        samples[start + index] += (
            math.sin(2 * math.pi * frequency * t) * math.exp(-t * 18) * amplitude
        )


def add_noise(
    samples: list[float],
    rate: int,
    start: int,
    duration: float,
    amplitude: float,
    decay: float,
    rng: random.Random,
) -> None:
    count = min(int(duration * rate), len(samples) - start)
    for index in range(count):
        t = index / rate
        samples[start + index] += rng.uniform(-1, 1) * math.exp(-t * decay) * amplitude


def synth_music(track: dict) -> list[float]:
    rate = 22050
    style = MUSIC_STYLES[track["style"]]
    bpm = track["bpm"]
    beat = 60.0 / bpm
    bar_seconds = beat * 4
    bars = track["bars"]
    total = int(bar_seconds * bars * rate)
    samples = [0.0] * total
    rng = random.Random(track["seed"])
    chords = track["chords"]

    for bar in range(bars):
        start = int(bar * bar_seconds * rate)
        root, triad = chords[bar % len(chords)]
        add_pad(samples, rate, start, bar_seconds, triad, style["pad"])

        for step in range(style["steps"] * 4):
            step_seconds = beat / style["steps"]
            step_start = start + int(step * step_seconds * rate)
            note = triad[step % 3]
            if style["octave"] == 2 and step % 4 == 2:
                note *= 2
            add_tone(
                samples,
                rate,
                step_start,
                step_seconds * (2 if track["style"] == "ambient" else 1),
                note,
                style["arp"],
                style["wave"],
                style["arp_decay"],
            )
            if style["hat"] > 0 and step % 2 == 1:
                add_noise(samples, rate, step_start, 0.03, style["hat"], 80, rng)

        for beat_index in range(4):
            beat_start = start + int(beat_index * beat * rate)
            add_tone(
                samples,
                rate,
                beat_start,
                beat * 0.9,
                root / 2,
                style["bass"],
                "sine",
                4.0,
            )
            if style["kick"] and (beat_index % 2 == 0 or track["style"] == "chip"):
                add_kick(samples, rate, beat_start, 0.35)
            if style["snare"] and beat_index in (1, 3):
                add_noise(samples, rate, beat_start, 0.09, 0.12, 35, rng)

    return fade_edges(samples)


def ogg_crc(data: bytes) -> int:
    crc = 0
    for byte in data:
        crc ^= byte << 24
        for _ in range(8):
            if crc & 0x80000000:
                crc = ((crc << 1) ^ 0x04C11DB7) & 0xFFFFFFFF
            else:
                crc = (crc << 1) & 0xFFFFFFFF
    return crc


def normalize_ogg(path: str, serial: int = 0x524F4249) -> None:
    """Replace the random Ogg stream serial and fix page CRCs.

    ffmpeg picks a random serial on every run. A fixed serial makes the
    checked-in OGG reproducible.
    """
    data = bytearray(open(path, "rb").read())
    offset = 0
    while offset + 27 <= len(data):
        if data[offset : offset + 4] != b"OggS":
            raise RuntimeError(f"{path}: bad Ogg page at {offset}")
        segment_count = data[offset + 26]
        table_end = offset + 27 + segment_count
        body_size = sum(data[offset + 27 : table_end])
        page_end = table_end + body_size
        data[offset + 14 : offset + 18] = struct.pack("<I", serial)
        data[offset + 22 : offset + 26] = b"\x00\x00\x00\x00"
        checksum = ogg_crc(bytes(data[offset:page_end]))
        data[offset + 22 : offset + 26] = struct.pack("<I", checksum)
        offset = page_end
    if offset != len(data):
        raise RuntimeError(f"{path}: trailing bytes after the last Ogg page")
    with open(path, "wb") as handle:
        handle.write(data)


def sprite_player() -> Canvas:
    c = Canvas(16, 16)
    c.circle(8, 8, 6.5, rgba("ink"))
    c.circle(8, 8, 5.5, rgba("bone"))
    c.rect(10, 5, 3, 2, rgba("cyan"))
    c.rect(4, 11, 2, 2, rgba("blue"))
    c.rect(10, 11, 2, 2, rgba("blue"))
    c.rect(7, 13, 2, 2, rgba("orange"))
    return c


def sprite_enemy() -> Canvas:
    c = Canvas(16, 16)
    c.circle(8, 8, 6.5, rgba("ink"))
    c.circle(8, 8, 5.5, rgba("red"))
    c.rect(5, 6, 2, 2, rgba("ink"))
    c.rect(9, 6, 2, 2, rgba("ink"))
    c.rect(6, 11, 4, 1, rgba("dark_red"))
    c.set(2, 4, rgba("dark_red"))
    c.set(13, 4, rgba("dark_red"))
    c.set(2, 12, rgba("dark_red"))
    c.set(13, 12, rgba("dark_red"))
    return c


def sprite_shot() -> Canvas:
    c = Canvas(16, 16)
    c.rect(7, 3, 2, 10, rgba("yellow"))
    c.rect(6, 5, 4, 6, rgba("yellow"))
    c.rect(7, 5, 2, 6, rgba("white"))
    return c


def sprite_gem() -> Canvas:
    c = Canvas(16, 16)
    for y in range(4, 12):
        span = 4 - abs(y - 8)
        c.rect(8 - span, y, span * 2, 1, rgba("green"))
    c.outline(5, 7, 7, 3, rgba("dark_green"))
    c.rect(7, 6, 2, 2, rgba("white"))
    return c


def sprite_particle() -> Canvas:
    c = Canvas(16, 16)
    c.rect(7, 3, 2, 10, rgba("orange"))
    c.rect(3, 7, 10, 2, rgba("orange"))
    c.rect(7, 7, 2, 2, rgba("yellow"))
    return c


def sprite_logo() -> Canvas:
    c = Canvas(16, 16)
    c.ring(8, 8, 6.5, 1.5, rgba("cyan"))
    c.circle(8, 8, 2.5, rgba("white"))
    c.set(13, 3, rgba("yellow"))
    return c


def sprite_play() -> Canvas:
    c = Canvas(16, 16)
    for y in range(3, 14):
        span = max(1, 9 - abs(y - 8))
        c.rect(4, y, span, 1, rgba("green"))
    for y in range(4, 13):
        span = max(1, 7 - abs(y - 8))
        c.rect(5, y, span, 1, rgba("dark_green"))
    for y in range(5, 12):
        span = max(1, 5 - abs(y - 8))
        c.rect(6, y, span, 1, rgba("green"))
    return c


def sprite_gear() -> Canvas:
    c = Canvas(16, 16)
    c.circle(8, 8, 5.5, rgba("stone"))
    c.circle(8, 8, 2.0, rgba("ink"))
    for x, y in ((7, 1), (7, 13), (1, 7), (13, 7)):
        c.rect(x, y, 2, 2, rgba("stone"))
    return c


def sprite_close() -> Canvas:
    c = Canvas(16, 16)
    c.line(3, 3, 12, 12, rgba("red"))
    c.line(12, 3, 3, 12, rgba("red"))
    c.line(4, 3, 13, 12, rgba("dark_red"))
    return c


def sprite_speaker() -> Canvas:
    c = Canvas(16, 16)
    c.rect(2, 6, 3, 4, rgba("bone"))
    for y in range(4, 12):
        span = max(1, 5 - abs(y - 8))
        c.rect(5, y, span, 1, rgba("bone"))
    for x, span in ((11, 3), (13, 5)):
        c.set(x, 8, rgba("cyan"))
        for offset in range(1, span // 2 + 1):
            c.set(x, 8 - offset, rgba("cyan"))
            c.set(x, 8 + offset, rgba("cyan"))
    return c


def sprite_bug() -> Canvas:
    c = Canvas(16, 16)
    c.circle(8, 8, 4.5, rgba("purple"))
    c.line(5, 4, 2, 2, rgba("ink"))
    c.line(11, 4, 14, 2, rgba("ink"))
    c.line(5, 12, 2, 14, rgba("ink"))
    c.line(11, 12, 14, 14, rgba("ink"))
    c.rect(6, 7, 1, 2, rgba("white"))
    c.rect(9, 7, 1, 2, rgba("white"))
    return c


def sprite_home() -> Canvas:
    c = Canvas(16, 16)
    for y in range(3, 9):
        span = (y - 2) * 2
        c.rect(8 - span // 2, y, span, 1, rgba("yellow"))
    c.rect(4, 9, 8, 5, rgba("stone"))
    c.rect(7, 11, 2, 3, rgba("ink"))
    return c


def sprite_refresh() -> Canvas:
    c = Canvas(16, 16)
    c.ring(8, 8, 6, 1.5, rgba("blue"))
    c.rect(8, 2, 5, 2, rgba("blue"))
    c.line(12, 2, 12, 6, rgba("blue"))
    c.rect(8, 2, 1, 1, rgba("white"))
    c.line(9, 3, 11, 3, rgba("white"))
    return c


def build_icon_sheet(icons: list[tuple[str, Canvas]], columns: int = 4) -> tuple[Canvas, list[dict]]:
    cell = 16
    rows = (len(icons) + columns - 1) // columns
    sheet = Canvas(columns * cell, rows * cell)
    tiles = []
    for index, (name, sprite) in enumerate(icons):
        x = (index % columns) * cell
        y = (index // columns) * cell
        sheet.blit(sprite, x, y)
        tiles.append(
            {
                "name": name,
                "source": [float(x), float(y), float(cell), float(cell)],
                "origin": [8, 8],
            }
        )
    return sheet, tiles


def build_badge() -> Canvas:
    c = Canvas(48, 48)
    c.rect(0, 0, 48, 48, rgba("ink"))
    c.rect(2, 2, 44, 44, rgba("stone"))
    c.rect(4, 4, 40, 40, rgba("deep"))
    c.outline(6, 6, 36, 36, rgba("slate"))
    c.rect(6, 6, 5, 2, rgba("yellow"))
    c.rect(6, 6, 2, 5, rgba("yellow"))
    c.rect(37, 6, 5, 2, rgba("cyan"))
    c.rect(40, 6, 2, 5, rgba("cyan"))
    c.rect(6, 40, 5, 2, rgba("cyan"))
    c.rect(6, 37, 2, 5, rgba("cyan"))
    c.rect(37, 40, 5, 2, rgba("yellow"))
    c.rect(40, 37, 2, 5, rgba("yellow"))
    c.circle(24, 24, 8, rgba("slate"))
    c.circle(24, 24, 6, rgba("blue"))
    c.rect(23, 15, 2, 18, rgba("white"))
    c.rect(15, 23, 18, 2, rgba("white"))
    return c


def build_bunny() -> Canvas:
    c = Canvas(16, 16)
    c.rect(2, 6, 11, 9, rgba("ink"))
    c.rect(3, 7, 9, 7, rgba("white"))
    c.rect(3, 1, 3, 7, rgba("ink"))
    c.rect(10, 1, 3, 7, rgba("ink"))
    c.rect(4, 2, 1, 5, rgba("white"))
    c.rect(11, 2, 1, 5, rgba("white"))
    c.rect(4, 2, 1, 3, rgba("ash"))
    c.rect(11, 2, 1, 3, rgba("ash"))
    c.rect(5, 9, 2, 2, rgba("cyan"))
    c.rect(9, 9, 2, 2, rgba("cyan"))
    c.rect(8, 12, 1, 1, rgba("ash"))
    return c


def build_tire() -> Canvas:
    c = Canvas(32, 32)
    c.circle(16, 16, 15.5, rgba("ink"))
    c.circle(16, 16, 13.5, rgba("stone"))
    c.circle(16, 16, 11.5, rgba("ink"))
    c.circle(16, 16, 9.5, rgba("dark_red"))

    for step in range(12):
        angle = step * 2 * math.pi / 12
        x = int(16 + math.cos(angle) * 13)
        y = int(16 + math.sin(angle) * 13)
        c.rect(x - 1, y - 1, 3, 3, rgba("ink"))

    for step in range(6):
        angle = step * 2 * math.pi / 6
        x = int(16 + math.cos(angle) * 9)
        y = int(16 + math.sin(angle) * 9)
        c.line(16, 16, x, y, rgba("bone"))

    c.circle(16, 16, 5, rgba("ash"))
    c.circle(16, 16, 2.5, rgba("yellow"))
    return c


def build_menu_background() -> Canvas:
    c = Canvas(1280, 720)
    c.rect(0, 0, 1280, 720, rgba("deep"))
    for y in range(0, 720, 32):
        for x in range(0, 1280, 32):
            color = "slate" if (x // 32 + y // 32) % 2 == 0 else "deep"
            c.rect(x, y, 32, 32, rgba(color))

    center_x, center_y = 640.0, 360.0
    c.circle(center_x, center_y, 330, rgba("slate"))
    c.circle(center_x, center_y, 310, rgba("deep"))
    c.ring(center_x, center_y, 330, 4, rgba("stone"))
    c.ring(center_x, center_y, 250, 2, rgba("slate"))
    c.ring(center_x, center_y, 170, 2, rgba("slate"))

    for step in range(8):
        angle = step * math.pi / 4
        x = center_x + math.cos(angle) * 330
        y = center_y + math.sin(angle) * 330
        c.line(int(center_x), int(center_y), int(x), int(y), rgba("slate"))
    for step in range(4):
        angle = math.pi / 4 + step * math.pi / 2
        x = center_x + math.cos(angle) * 310
        y = center_y + math.sin(angle) * 310
        c.line(int(center_x), int(center_y), int(x), int(y), rgba("cyan"))

    for x, y in ((40, 40), (1240, 40), (40, 680), (1240, 680)):
        c.rect(x - 20 if x > 640 else x, y - 20 if y > 360 else y, 20, 3, rgba("yellow"))
        c.rect(x - 20 if x > 640 else x, y - 20 if y > 360 else y, 3, 20, rgba("yellow"))

    c.outline(0, 0, 1280, 720, rgba("ink"))
    c.outline(8, 8, 1264, 704, rgba("stone"))
    return c


def write_descriptor(path: str, tiles: list[dict]) -> None:
    data = {"tiles": tiles, "animations": []}
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8") as handle:
        json.dump(data, handle, indent=2)
        handle.write("\n")


def write_json(path: str, data: dict) -> None:
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8") as handle:
        json.dump(data, handle, indent=2)
        handle.write("\n")


def nearest_scale(canvas: Canvas, width: int, height: int) -> Canvas:
    scaled = Canvas(width, height)
    for y in range(height):
        source_y = min(y * canvas.height // height, canvas.height - 1)
        for x in range(width):
            source_x = min(x * canvas.width // width, canvas.width - 1)
            scaled.set(x, y, canvas.get(source_x, source_y))
    return scaled


def fit_canvas(canvas: Canvas, max_width: int, max_height: int) -> Canvas:
    """Scale a canvas to fit a box. Small art grows by an integer factor."""
    upscale = min(max_width // canvas.width, max_height // canvas.height)
    if upscale > 1:
        factor = min(upscale, 8)
        return nearest_scale(canvas, canvas.width * factor, canvas.height * factor)
    scale = min(max_width / canvas.width, max_height / canvas.height)
    return nearest_scale(
        canvas,
        max(1, int(canvas.width * scale)),
        max(1, int(canvas.height * scale)),
    )


def draw_checker(
    canvas: Canvas, x: int, y: int, width: int, height: int, size: int = 8
) -> None:
    light = rgba("ash")
    dark = rgba("stone")
    for py in range(y, y + height):
        for px in range(x, x + width):
            color = light if ((px - x) // size + (py - y) // size) % 2 == 0 else dark
            canvas.set(px, py, color)


def build_preview_sheet(images: list[tuple[str, Canvas]]) -> Canvas:
    cell_width, cell_height = 360, 220
    margin, gap = 16, 16
    columns = 2
    rows = (len(images) + columns - 1) // columns
    sheet = Canvas(
        margin * 2 + columns * cell_width + (columns - 1) * gap,
        margin * 2 + rows * cell_height + (rows - 1) * gap + 48,
    )
    sheet.rect(0, 0, sheet.width, sheet.height, rgba("deep"))

    for index, (_, canvas) in enumerate(images):
        cell_x = margin + (index % columns) * (cell_width + gap)
        cell_y = margin + (index // columns) * (cell_height + gap)
        draw_checker(sheet, cell_x, cell_y, cell_width, cell_height)
        fitted = fit_canvas(canvas, cell_width - 16, cell_height - 16)
        sheet.blit(
            fitted,
            cell_x + (cell_width - fitted.width) // 2,
            cell_y + (cell_height - fitted.height) // 2,
        )
        sheet.outline(cell_x, cell_y, cell_width, cell_height, rgba("slate"))

    strip_y = margin + rows * cell_height + (rows - 1) * gap + 8
    swatch = 32
    for index, (_, rgb) in enumerate(PALETTE):
        sheet.rect(margin + index * (swatch + 4), strip_y, swatch, swatch, (*rgb, 255))
    return sheet


def write_audio_previews(asset_root: str, preview_dir: str) -> None:
    if not shutil.which("ffmpeg"):
        raise SystemExit("ffmpeg is required to write audio previews")
    audio_dir = os.path.join(preview_dir, "audio")
    os.makedirs(audio_dir, exist_ok=True)
    for name in MUSIC_PATHS:
        source = os.path.join(asset_root, MUSIC_PATHS[name])
        subprocess.run(
            [
                "ffmpeg",
                "-y",
                "-loglevel",
                "error",
                "-i",
                source,
                "-lavfi",
                "showwavespic=s=640x128:colors=#C4C4D0",
                "-frames:v",
                "1",
                os.path.join(audio_dir, f"{name}.wave.png"),
            ],
            check=True,
        )
        subprocess.run(
            [
                "ffmpeg",
                "-y",
                "-loglevel",
                "error",
                "-i",
                source,
                "-lavfi",
                "showspectrumpic=s=640x256:legend=0",
                "-frames:v",
                "1",
                os.path.join(audio_dir, f"{name}.spec.png"),
            ],
            check=True,
        )


def write_previews(
    asset_root: str, preview_dir: str, images: list[tuple[str, Canvas]]
) -> None:
    os.makedirs(preview_dir, exist_ok=True)
    write_png(os.path.join(preview_dir, "sprites.png"), build_preview_sheet(images))
    write_audio_previews(asset_root, preview_dir)
    print(
        f"preview: wrote {len(images)} images and {len(MUSIC_PATHS) * 2} audio views"
        f" under {os.path.relpath(preview_dir, ROOT)}"
    )


def main() -> None:
    parser = argparse.ArgumentParser(description="Generate the examples asset pack.")
    parser.add_argument("--out", default=ASSET_ROOT, help="output root for the pack")
    parser.add_argument("--preview", metavar="DIR", help="write review images here")
    args = parser.parse_args()

    asset_root = os.path.abspath(args.out)
    os.makedirs(os.path.join(asset_root, "shared"), exist_ok=True)

    entries: list[dict] = []
    images: list[tuple[str, Canvas]] = []

    def emit_json(relative_path: str, data: dict) -> None:
        write_json(os.path.join(asset_root, relative_path), data)
        entries.append({"path": relative_path, "type": "json"})

    def emit_descriptor(relative_path: str, tiles: list[dict]) -> None:
        write_descriptor(os.path.join(asset_root, relative_path), tiles)
        entries.append({"path": relative_path, "type": "json"})

    def emit_image(
        relative_path: str, canvas: Canvas, *, alpha: bool, max_colors: int
    ) -> None:
        write_png(os.path.join(asset_root, relative_path), canvas)
        entries.append(
            {
                "path": relative_path,
                "type": "png",
                "width": canvas.width,
                "height": canvas.height,
                "alpha": alpha,
                "max_colors": max_colors,
            }
        )
        images.append((relative_path, canvas))

    def emit_wav(relative_path: str, samples: list[float]) -> None:
        write_wav(os.path.join(asset_root, relative_path), samples)
        entries.append(
            {
                "path": relative_path,
                "type": "wav",
                "sample_rate": SAMPLE_RATE,
                "channels": 1,
                "duration": round(len(samples) / SAMPLE_RATE, 3),
                "tolerance": 0.01,
                "peak": [0.1, 1.0],
            }
        )

    def emit_ogg(relative_path: str, samples: list[float]) -> None:
        output = os.path.join(asset_root, relative_path)
        wav_path = os.path.splitext(output)[0] + ".wav"
        write_wav(wav_path, samples)
        subprocess.run(
            [
                "ffmpeg",
                "-y",
                "-loglevel",
                "error",
                "-fflags",
                "+bitexact",
                "-i",
                wav_path,
                "-c:a",
                "libvorbis",
                "-q:a",
                "3",
                "-flags:a",
                "+bitexact",
                "-serial_offset",
                "1",
                output,
            ],
            check=True,
        )
        normalize_ogg(output)
        os.remove(wav_path)
        entries.append(
            {
                "path": relative_path,
                "type": "ogg",
                "sample_rate": SAMPLE_RATE,
                "channels": 1,
                "duration": round(len(samples) / SAMPLE_RATE, 3),
                "tolerance": 0.1,
            }
        )

    palette = {
        "name": "robi2d_examples",
        "colors": [{"name": name, "hex": "#%02X%02X%02X" % rgb} for name, rgb in PALETTE],
        "note": "RGBA output. Transparent pixels are alpha 0 and are not a palette color.",
    }
    emit_json("shared/palette.json", palette)

    icons = [
        ("logo", sprite_logo()),
        ("play", sprite_play()),
        ("gear", sprite_gear()),
        ("close", sprite_close()),
        ("speaker", sprite_speaker()),
        ("bug", sprite_bug()),
        ("home", sprite_home()),
        ("refresh", sprite_refresh()),
    ]
    icon_sheet, icon_tiles = build_icon_sheet(icons)
    emit_image("shared/atlas.png", icon_sheet, alpha=True, max_colors=16)
    emit_descriptor("shared/atlas.json", icon_tiles)

    badge = build_badge()
    emit_image("shared/ui.png", badge, alpha=True, max_colors=16)
    emit_descriptor(
        "shared/ui.json",
        [{"name": "badge", "source": [0.0, 0.0, 48.0, 48.0], "origin": [24, 24]}],
    )

    emit_image(
        "shared/menu_background.png",
        build_menu_background(),
        alpha=False,
        max_colors=16,
    )

    for name, samples in synth_sfx().items():
        emit_wav(os.path.join("shared", "sfx", name), samples)

    if not shutil.which("ffmpeg"):
        raise SystemExit("ffmpeg is required to build the OGG music loops")
    for name in MUSIC_PATHS:
        emit_ogg(MUSIC_PATHS[name], synth_music(MUSIC_TRACKS[name]))

    bh_icons = [
        ("player", sprite_player()),
        ("enemy", sprite_enemy()),
        ("shot", sprite_shot()),
        ("gem", sprite_gem()),
        ("particle", sprite_particle()),
    ]
    bh_sheet, bh_tiles = build_icon_sheet(bh_icons, columns=5)
    emit_image("bullet_heaven/atlas.png", bh_sheet, alpha=True, max_colors=16)
    emit_descriptor("bullet_heaven/atlas.json", bh_tiles)

    emit_image("trials/atlas.png", build_tire(), alpha=True, max_colors=16)
    emit_descriptor(
        "trials/atlas.json",
        [{"name": "tire", "source": [0.0, 0.0, 32.0, 32.0], "origin": [16, 16]}],
    )

    emit_image("bunnymark/bunny.png", build_bunny(), alpha=True, max_colors=16)

    manifest = {
        "version": 1,
        "root": "assets/examples",
        "palette": "shared/palette.json",
        "assets": entries,
    }
    write_json(os.path.join(asset_root, "manifest.json"), manifest)

    if args.preview:
        write_previews(asset_root, os.path.abspath(args.preview), images)

    print(f"assets: wrote pack under {os.path.relpath(asset_root, ROOT)}")


if __name__ == "__main__":
    main()
