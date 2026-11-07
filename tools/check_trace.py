#!/usr/bin/env python3
"""Check a play trace against a scenario's expect block.

Usage: check_trace.py <trace.jsonl> <scenario.json>

`final` compares the last frame. `min` requires every frame to be at or above
the value. `max` requires every frame to be at or below the value. `reached`
requires at least one frame to reach the value.
"""

from __future__ import annotations

import json
import sys


def load_frames(path: str) -> list[dict]:
    frames = []
    with open(path, encoding="utf-8") as handle:
        for line in handle:
            if line.strip():
                frames.append(json.loads(line))
    return frames


def main(argv: list[str]) -> int:
    if len(argv) != 3:
        print("usage: check_trace.py <trace.jsonl> <scenario.json>", file=sys.stderr)
        return 2

    trace_path, scenario_path = argv[1], argv[2]
    try:
        frames = load_frames(trace_path)
        with open(scenario_path, encoding="utf-8") as handle:
            scenario = json.load(handle)
    except (OSError, json.JSONDecodeError) as error:
        print(f"check-trace: {error}", file=sys.stderr)
        return 1

    if not frames:
        print(f"check-trace: {trace_path} has no frames", file=sys.stderr)
        return 1

    last = frames[-1]
    expect = scenario.get("expect", {})
    errors = []

    for key, value in expect.get("final", {}).items():
        observed = last.get(key)
        if observed != value:
            errors.append(f"final {key}: expected {value!r}, got {observed!r}")

    for key, value in expect.get("min", {}).items():
        observed = min((frame.get(key, 0) for frame in frames), default=0)
        if observed < value:
            errors.append(f"min {key}: expected >= {value!r}, got {observed!r}")

    for key, value in expect.get("max", {}).items():
        observed = max((frame.get(key, 0) for frame in frames), default=0)
        if observed > value:
            errors.append(f"max {key}: expected <= {value!r}, got {observed!r}")

    for key, value in expect.get("reached", {}).items():
        observed = max((frame.get(key, 0) for frame in frames), default=0)
        if observed < value:
            errors.append(f"reached {key}: expected >= {value!r}, got {observed!r}")

    if errors:
        for message in errors:
            print(f"check-trace: {message}", file=sys.stderr)
        return 1

    print(f"check-trace: {scenario_path} passed ({len(frames)} frames)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
