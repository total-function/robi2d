#!/usr/bin/env python3
"""Validate the examples asset pack against its manifest.

Checks:
- every manifest entry exists, and every pack file is listed;
- PNG size, alpha, and palette size;
- WAV sample rate, channels, duration, and peak level;
- OGG sample rate, channels, duration, and peak level;
- JSON parses, and atlas tiles fit inside their image with unique names;
- the palette has unique colors.

Run it with `make check-assets` or `make assets`.
"""

from __future__ import annotations

import json
import os
import struct
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
ASSET_ROOT = os.path.join(ROOT, "assets", "examples")
MANIFEST_PATH = os.path.join(ASSET_ROOT, "manifest.json")

errors: list[str] = []


def fail(message: str) -> None:
    errors.append(message)


def rel(path: str) -> str:
    return os.path.relpath(path, ROOT)


def run(command: list[str]) -> str:
    result = subprocess.run(command, capture_output=True, text=True)
    if result.returncode != 0:
        raise RuntimeError(result.stderr.strip() or "command failed")
    return result.stdout


def check_palette(path: str) -> list[str]:
    with open(path, encoding="utf-8") as handle:
        data = json.load(handle)
    colors = data.get("colors", [])
    if not colors:
        fail(f"{rel(path)}: palette has no colors")
        return []
    names = set()
    values = []
    for entry in colors:
        name = entry.get("name")
        hex_value = entry.get("hex", "")
        if not name or name in names:
            fail(f"{rel(path)}: bad or duplicate color name {name!r}")
        names.add(name)
        if not (len(hex_value) == 7 and hex_value.startswith("#")):
            fail(f"{rel(path)}: bad hex {hex_value!r}")
        values.append(hex_value.upper())
    if len(values) != len(set(values)):
        fail(f"{rel(path)}: duplicate palette colors")
    if len(values) > 32:
        fail(f"{rel(path)}: {len(values)} colors is more than 32")
    return values


def png_facts(path: str) -> tuple[int, int, list[str]]:
    size = run(["magick", "identify", "-format", "%w %h", path])
    width_text, height_text = size.split()
    histogram = run(["magick", path, "-depth", "8", "-format", "%c", "histogram:info:-"])
    colors = []
    for line in histogram.splitlines():
        # ImageMagick prints "... #RRGGBBAA ..." for alpha images and "#RRGGBB" otherwise.
        token = line.split("#")[-1].split(" ")[0]
        if token and token not in colors:
            alpha = token[-2:] if len(token) == 8 else "FF"
            if alpha != "00":
                colors.append(token[:6])
    return int(width_text), int(height_text), colors


def check_png(entry: dict, path: str) -> None:
    width, height, colors = png_facts(path)
    expected_width = int(entry.get("width", 0))
    expected_height = int(entry.get("height", 0))
    if (width, height) != (expected_width, expected_height):
        fail(f"{rel(path)}: size {width}x{height}, expected {expected_width}x{expected_height}")
    if entry.get("alpha"):
        out = run(["magick", "identify", "-format", "%[channels]", path])
        if "a" not in out.lower():
            fail(f"{rel(path)}: expected alpha, channels are {out}")
    max_colors = int(entry.get("max_colors", 0))
    if max_colors and len(colors) > max_colors:
        fail(f"{rel(path)}: {len(colors)} visible colors, max {max_colors}")


def check_wav(entry: dict, path: str) -> None:
    with open(path, "rb") as handle:
        data = handle.read()
    if data[:4] != b"RIFF" or data[8:12] != b"WAVE":
        fail(f"{rel(path)}: not a RIFF WAVE file")
        return
    offset = 12
    fmt = None
    samples = None
    while offset + 8 <= len(data):
        kind = data[offset : offset + 4]
        size = struct.unpack("<I", data[offset + 4 : offset + 8])[0]
        body = data[offset + 8 : offset + 8 + size]
        if kind == b"fmt ":
            fmt = struct.unpack("<HHIIHH", body[:16])
        elif kind == b"data":
            samples = body
        offset += 8 + size + (size % 2)
    if fmt is None or samples is None:
        fail(f"{rel(path)}: missing fmt or data chunk")
        return
    _, channels, sample_rate, _, _, bits = fmt
    if bits != 16:
        fail(f"{rel(path)}: expected 16-bit samples, got {bits}")
    expected_rate = int(entry.get("sample_rate", 0))
    expected_channels = int(entry.get("channels", 0))
    if expected_rate and sample_rate != expected_rate:
        fail(f"{rel(path)}: sample rate {sample_rate}, expected {expected_rate}")
    if expected_channels and channels != expected_channels:
        fail(f"{rel(path)}: {channels} channels, expected {expected_channels}")
    frame_count = len(samples) // (channels * 2)
    duration = frame_count / sample_rate if sample_rate else 0
    expected_duration = float(entry.get("duration", 0))
    tolerance = float(entry.get("tolerance", 0.02))
    if expected_duration and abs(duration - expected_duration) > tolerance:
        fail(f"{rel(path)}: duration {duration:.3f}s, expected {expected_duration:.3f}s")
    peak = 0
    for index in range(0, len(samples) - 1, 2):
        peak = max(peak, abs(struct.unpack("<h", samples[index : index + 2])[0]))
    peak_level = peak / 32767
    low, high = entry.get("peak", [0.0, 1.0])
    if not (low <= peak_level <= high):
        fail(f"{rel(path)}: peak {peak_level:.2f} outside {low} to {high}")


def check_ogg(entry: dict, path: str) -> None:
    probe = run(
        [
            "ffprobe",
            "-v",
            "error",
            "-select_streams",
            "a:0",
            "-show_entries",
            "stream=sample_rate,channels",
            "-show_entries",
            "format=duration",
            "-of",
            "json",
            path,
        ]
    )
    data = json.loads(probe)
    stream = data["streams"][0]
    duration = float(data["format"]["duration"])
    expected_rate = int(entry.get("sample_rate", 0))
    expected_channels = int(entry.get("channels", 0))
    if expected_rate and int(stream["sample_rate"]) != expected_rate:
        fail(f"{rel(path)}: sample rate {stream['sample_rate']}, expected {expected_rate}")
    if expected_channels and int(stream["channels"]) != expected_channels:
        fail(f"{rel(path)}: {stream['channels']} channels, expected {expected_channels}")
    tolerance = float(entry.get("tolerance", 0.05))
    expected_duration = float(entry.get("duration", 0))
    if expected_duration and abs(duration - expected_duration) > tolerance:
        fail(f"{rel(path)}: duration {duration:.3f}s, expected {expected_duration:.3f}s")
    volumes = subprocess.run(
        ["ffmpeg", "-hide_banner", "-i", path, "-af", "volumedetect", "-f", "null", "-"],
        capture_output=True,
        text=True,
    )
    peak_line = [line for line in volumes.stderr.splitlines() if "max_volume" in line]
    if not peak_line:
        fail(f"{rel(path)}: could not read peak level")
        return
    peak_db = float(peak_line[0].split("max_volume:")[1].split("dB")[0].strip())
    if peak_db > -0.1:
        fail(f"{rel(path)}: peak {peak_db:.1f} dB is clipping")
    if peak_db < -30:
        fail(f"{rel(path)}: peak {peak_db:.1f} dB is too quiet")


def check_descriptors(manifest: dict, entries: list[dict]) -> None:
    images = {
        os.path.splitext(entry["path"])[0]: os.path.join(ASSET_ROOT, entry["path"])
        for entry in entries
        if entry.get("type") == "png"
    }
    for entry in entries:
        if entry.get("type") != "json" or not entry["path"].endswith(".json"):
            continue
        if entry["path"].endswith("manifest.json") or entry["path"].endswith("palette.json"):
            continue
        path = os.path.join(ASSET_ROOT, entry["path"])
        with open(path, encoding="utf-8") as handle:
            data = json.load(handle)
        tiles = data.get("tiles", [])
        if not isinstance(tiles, list):
            fail(f"{rel(path)}: tiles is not a list")
            continue
        names = set()
        image_path = images.get(os.path.splitext(entry["path"])[0])
        width = height = 0
        if image_path:
            width, height, _ = png_facts(image_path)
        for tile in tiles:
            name = tile.get("name")
            if not name or name in names:
                fail(f"{rel(path)}: bad or duplicate tile name {name!r}")
            names.add(name)
            source = tile.get("source", [0, 0, 0, 0])
            if len(source) != 4:
                fail(f"{rel(path)}: tile {name!r} source is not 4 numbers")
                continue
            x, y, w, h = [float(value) for value in source]
            if w <= 0 or h <= 0:
                fail(f"{rel(path)}: tile {name!r} has an empty source")
            if image_path and (x < 0 or y < 0 or x + w > width or y + h > height):
                fail(
                    f"{rel(path)}: tile {name!r} source {source} is outside {width}x{height}"
                )
        origins = [tile.get("origin") for tile in tiles]
        for origin in origins:
            if origin is not None and len(origin) != 2:
                fail(f"{rel(path)}: tile origin is not 2 numbers")


def main() -> int:
    if not os.path.exists(MANIFEST_PATH):
        print(f"check-assets: missing {rel(MANIFEST_PATH)}", file=sys.stderr)
        return 1
    with open(MANIFEST_PATH, encoding="utf-8") as handle:
        manifest = json.load(handle)
    entries = manifest.get("assets", [])
    by_path = {}
    for entry in entries:
        path = entry.get("path")
        if not path:
            fail("manifest: entry without a path")
            continue
        if path in by_path:
            fail(f"manifest: duplicate entry {path}")
        by_path[path] = entry

    palette_path = os.path.join(ASSET_ROOT, manifest.get("palette", "shared/palette.json"))
    if os.path.exists(palette_path):
        check_palette(palette_path)

    on_disk = set()
    for base, _, files in os.walk(ASSET_ROOT):
        for name in files:
            if name == "README.md" or name == "manifest.json":
                continue
            full = os.path.join(base, name)
            path = os.path.relpath(full, ASSET_ROOT)
            on_disk.add(path)

    missing = sorted(on_disk - set(by_path))
    unused = sorted(set(by_path) - on_disk)
    for path in missing:
        fail(f"manifest: {path} is in the pack but not listed")
    for path in unused:
        fail(f"manifest: {path} is listed but missing")

    for path, entry in sorted(by_path.items()):
        full = os.path.join(ASSET_ROOT, path)
        if not os.path.exists(full):
            continue
        kind = entry.get("type")
        try:
            if kind == "png":
                check_png(entry, full)
            elif kind == "wav":
                check_wav(entry, full)
            elif kind == "ogg":
                check_ogg(entry, full)
            elif kind == "json":
                with open(full, encoding="utf-8") as handle:
                    json.load(handle)
            else:
                fail(f"{rel(full)}: unknown type {kind!r}")
        except (RuntimeError, KeyError, ValueError, json.JSONDecodeError) as error:
            fail(f"{rel(full)}: {error}")

    check_descriptors(manifest, entries)

    if errors:
        for message in errors:
            print(f"check-assets: {message}", file=sys.stderr)
        return 1
    print(f"check-assets: {len(entries)} assets passed")
    return 0


if __name__ == "__main__":
    sys.exit(main())
