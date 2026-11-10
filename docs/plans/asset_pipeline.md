# Asset pipeline plan

Status: M0 and M1 are complete. M2 is next.

This plan replaces the Python asset generator with deterministic, agent-usable
Odin tools. It covers 2D vector art, skeletal animation, and music.

The old pack in `assets/examples/` still feeds the games. The new vector pack in
`assets/vector/` is built and checked, but it is not wired into a game yet. The
legacy Python pipeline stays until M3.

## Goals

- Use Odin and bash. Do not add Python.
- Keep every asset source as text under `assets/src/`.
- Make every output deterministic and checked in.
- Give agents a build, check, preview, and repair loop.
- Build 2D art from vector parts that a skeleton can animate.
- Build music with a tracker and soundfonts, not only simple oscillators.

`ffmpeg` is the only external binary. It encodes OGG music. Odin writes PNG,
WAV, JSON, reports, and preview images.

## Current state

### Completed

| Milestone | Commit | Result |
|---|---|---|
| M0 | `b2ca361` | Odin asset library and Odin trace checker |
| M1.1 | `7810195` | Vector geometry, SVG paths, strokes, rasterizer |
| M1.2a | `6ea33f5` | Palette, vector schema, part renderer |
| M1.2b | `a3c2285` | Atlas build, manifest v2, checker, preview |
| M1 | `97939e9` | `assetc` CLI, first real vector pack, docs |

### What works now

- `assetc build` compiles `.vec.json` sheets into a deterministic atlas, PNGs,
  an atlas descriptor, a palette copy, a manifest v2, and a report.
- `assetc check` verifies hashes, dimensions, alpha, palette limits, atlas
  bounds, paths, and budgets.
- `assetc preview` writes a contact sheet and `preview.json`.
- `make vector-assets`, `make check-vector`, and `make preview-vector` work.
- `make gate` includes `make check-vector`.
- The vector source pack is in `assets/src/examples/`.
- The generated vector pack is in `assets/vector/`.
- The shared atlas has 9 tiles: 8 icons at 16x16 and a badge at 48x48.
- The menu background is 1280x720 and uses only palette colors.
- Eight of nine icons match the legacy pack pixel for pixel. The badge differs
  by 24 boundary pixels. The background differs by 0.14 percent.

### Current test counts

| Suite | Tests |
|---|---|
| Engine unit | 775 |
| Integration | 38 |
| `tools/assetlib` | 242 |
| `tools/assetc` | 4 |
| `tools/check_trace` | 27 |
| Examples game | 76 |

### Key files

```text
tools/assetlib/          # build library
  geom.odin              # Vec2, Rect, Transform, Polyline
  path.odin              # SVG path parser and flattening
  stroke.odin            # stroke expansion
  raster.odin            # anti-aliased scanline rasterizer
  palette.odin           # palette parse and resolve
  vector.odin            # .vec.json schema and part render
  asset_pack.odin        # pack.json loader
  atlas_build.odin       # deterministic shelf packer
  asset_build.odin       # build, manifest, staging swap
  asset_check.odin       # output checks
  asset_preview.odin     # preview sheet
  manifest.odin          # manifest helpers
  report.odin            # diagnostics
  png_write.odin         # deterministic PNG writer
  wav_write.odin         # PCM WAV writer

tools/assetc/            # CLI
  main.odin
  main_test.odin

assets/src/examples/     # vector sources
  pack.json
  palette.json
  shared/atlas.vec.json
  shared/menu_background.vec.json

assets/vector/           # generated pack, checked in
  manifest.json
  palette.json
  shared/atlas.png
  shared/atlas.json
  shared/menu_background.png

docs/guides/vector_assets.md
```

## Locked decisions

| Area | Decision |
|---|---|
| Order | 2D assets first, then music |
| Vector source | JSON DSL with SVG path syntax |
| Art style | Existing examples keep pixel art. One new demo uses smooth vector |
| Skeleton | Runtime player in the engine, not baked frames |
| Music source | Tracker grid in JSON |
| Instruments | SF2 first, SFZ later if needed |
| Soundfonts | Fetch free fonts on demand. Allow local paid fonts |
| OGG | Keep `ffmpeg`. Odin does every other format |
| Editor | CLI plus preview images. No GUI yet |
| Migration | M1 builds the compiler. M3 moves the games to it |

## Remaining milestones

| Milestone | Focus | Done when |
|---|---|---|
| M2 | Rig compiler and skeleton runtime | A smooth-vector demo animates with bones |
| M3 | Full 2D migration and Python removal | Games use one Odin-built pack. No Python |
| M4 | Tracker core | Music tracks render from `.song.json` |
| M5 | SF2 instruments | Free SF2 tracks render and check |
| M6 | Docs and hardening | A new contributor can follow one guide |

---

## M2: Rig compiler and skeleton runtime

**Goal:** Animate vector parts with bones at runtime.

**Source files**

Add `.rig.json` files beside the art:

```json
{
  "version": 1,
  "name": "hero",
  "art": "hero.vec.json",
  "bones": [
    {"name": "root"},
    {"name": "chest", "parent": "root", "offset": [0, -20], "length": 18},
    {"name": "arm", "parent": "chest", "offset": [10, 0], "length": 24}
  ],
  "slots": [
    {"part": "arm", "bone": "arm", "offset": [0, 0], "z": 2}
  ],
  "animations": {
    "wave": {
      "duration": 1.0,
      "loop": true,
      "tracks": {
        "arm": {
          "rotate": [
            {"time": 0, "value": 0},
            {"time": 0.5, "value": 40},
            {"time": 1, "value": 0}
          ]
        }
      },
      "events": [{"time": 0.5, "name": "swish"}]
    }
  }
}
```

Rules:

- A bone has a parent, local offset, rotation, scale, and optional length.
- A slot binds one part to one bone. It has offset, rotation, scale, and z.
- An animation has duration, loop, tracks, and events.
- Tracks support rotate, translate, and scale.
- Rotation uses the shortest path.
- The compiler rejects parent cycles, missing bones, missing parts, duplicate
  names, and bad key times.
- The compiled rig JSON holds atlas tile rects and resolved bone indices.
- Mesh deformation, IK, skins, and attachment swapping are later work.

**Deliverables**

1. `tools/assetlib/rig.odin` and tests.
2. `assetc` support for rig input and compiled rig output.
3. `engine/skeleton.odin` and `engine/skeleton_animation.odin`.
4. Engine tests for transforms, sampling, events, loops, and bad input.
5. A new example scene named `skeleton_demo` in `game/examples/`.
6. Smooth-vector source art for the demo.
7. `docs/recipes/skeleton.md` and an update to the vector guide.

**Runtime API target**

- Load from bytes, so web builds keep using `#load`.
- `skeleton_play`, `skeleton_update`, `skeleton_draw`.
- Poll events between the previous and current time.
- Draw slots by z order.
- One active clip in the first pass. Crossfade can follow.

**Acceptance**

- `make gate` passes.
- `make test-game GAME=examples` passes.
- The new scene runs headless and draws in the demo.
- A preview shows several animation poses.
- `make api-index` is run for public engine API changes.
- Review signs off on transforms, ownership, draw order, and web loading.

**Do not include**

- Mesh deformation.
- IK constraints.
- Skins or equipment swapping.
- A GUI rig editor.

---

## M3: Full 2D migration and Python removal

**Goal:** One Odin-built pack feeds the games. No Python remains.

**Scope**

- Move every current 2D asset to vector sources:
  - shared icons, badge, and background;
  - bullet heaven atlas;
  - trials tire;
  - bunnymark bunny;
  - any remaining PNG that the pack uses.
- Move the generated pack to the path the games load, or update every game asset
  constant and `#load` path to the new pack.
- Port the current SFX and music synth to an Odin temporary audio module.
- Replace `make assets`, `make check-assets`, `make check-assets-repro`, and
  `make preview` with Odin and bash.
- Port or replace `tools/assets/validate_assets.py`.
- Delete `tools/assets/generate_assets.py` and
  `tools/assets/validate_assets.py`.
- Update the manifest to one version 2 pack.
- Update examples, docs, and provenance.

**Acceptance**

- `make assets` runs without Python.
- `make check-assets` and `make check-assets-repro` pass.
- `make preview` writes the contact sheet and audio views.
- No Python file remains in the repository or in a Makefile target.
- `game/examples` loads the new pack and still has shape fallbacks.
- Headless and web builds still work.
- Pack size and web `#load` size stay within budget.

**Risks**

- The pixel art may drift from the legacy look. Keep a visual diff.
- The web build embeds assets with `#load`. Watch the size.
- The temporary Odin synth is throwaway work for M4.

---

## M4: Tracker core

**Goal:** Write music as a text tracker and render it deterministically.

**Source format**

`.song.json` with channels, orders, patterns, instruments, and tracker rows.

```json
{
  "bpm": 96,
  "rows_per_beat": 4,
  "channels": [{"name": "lead", "instrument": "gm:80"}],
  "instruments": {
    "gm:80": {"kind": "sf2", "bank": 0, "program": 80}
  },
  "orders": ["a", "a", "b"],
  "patterns": {
    "a": [["C-4 01 40", "...", "..."], ["D-4 01 3c", "...", "..."]]
  }
}
```

**Scope**

- Pattern sequencer and row effects.
- Built-in oscillator instruments as a fallback when no soundfont exists.
- WAV render at 44.1 kHz stereo.
- OGG through `ffmpeg` with a fixed serial.
- `trackc build`, `check`, and `preview`.
- Reports for peak, RMS, clipping, DC offset, silence, note counts, and
  per-channel levels.
- Previews for waveform and piano roll.
- Replace the temporary M3 synth loops.

**Acceptance**

- Nine example tracks render from `.song.json`.
- The same source renders identical bytes on a second run.
- Checks catch clipping, silence, bad rows, and missing instruments.
- `make gate` and the asset checks pass.

**Do not include**

- SF2 playback yet.
- Real-time tracker playback in the engine.
- A GUI tracker.

---

## M5: SF2 instruments

**Goal:** Use real sampled instruments from free soundfonts.

**Scope**

- SF2 RIFF parser: presets, instruments, zones, sample headers, sample data.
- Key and velocity ranges, loops, root key, tuning, pan, attenuation.
- Envelopes and sample playback with linear interpolation.
- Instrument mapping from `.song.json` to bank and program.
- `tools/fetch_soundfonts.sh` with an approved free list, SHA-256 checks, and
  license files.
- Local path override for paid fonts.
- Built-in oscillator fallback when a font is missing.
- Audio checks and previews.
- Update the music guide.

**Acceptance**

- Free SF2 presets render the nine tracks.
- The manifest records the font hash.
- A missing font fails with a clear message, or uses the fallback.
- `make assets` works offline with checked-in audio.
- Checks cover format, peak, clipping, and silence.

**Risks**

- SF2 parsing and envelopes are the largest audio task.
- Licenses must be recorded. Do not commit large banks.
- OGG output depends on the ffmpeg version.

---

## M6: Docs and hardening

**Goal:** Make the pipeline easy to continue and hard to break.

**Scope**

- JSON schemas for `.vec.json`, `.rig.json`, `.song.json`, and `pack.json`.
- Short recipes for a vector asset, a rig, and a music track.
- One agent guide that covers build, check, preview, and repair.
- Budget checks for atlas size, pack size, web `#load` size, and audio duration.
- `check-vector-repro` that builds into a temporary root and diffs the pack.
- More previews: pivot marks, animation strips, waveform, piano roll.
- Remove stale legacy docs and Makefile targets.
- Update `docs/plans/roadmap.md` and `docs/plans/backlog.md`.
- Record performance numbers and known limits.

**Acceptance**

- A new contributor can build the pack by following one guide.
- All gate and asset checks pass from a clean checkout.
- The plan and backlog match the code.

---

## How the work should be done

Use three roles. Keep them separate.

### Orchestrator

The orchestrator owns one milestone at a time.

1. Read this plan, `AGENTS.md`, and the relevant guide.
2. Split the milestone into slices that do not edit the same files.
3. Write an implementer prompt with:
   - goal and exact scope;
   - files to add or change;
   - constraints and non-goals;
   - tests and commands;
   - report format.
4. Run one implementer per slice. Run slices in parallel only when their files
   do not overlap.
5. After implementation, run an independent reviewer. Do not review your own
   work in the same session.
6. Send blockers and should-fix items back to the implementer.
7. Run the final gate and asset checks.
8. Commit only after the reviewer signs off.
9. Record the commit and the next step in this plan.
10. Stop at the milestone boundary unless the user asks to continue.

The orchestrator does not let an implementer commit. The orchestrator does not
run two implementers on the same files.

### Implementer

The implementer owns one slice.

1. Read `AGENTS.md`, `docs/guides/coding.md`, the relevant guide, and the
   existing code.
2. Keep changes inside the assigned files.
3. Add tests for success and failure paths.
4. Run the targeted tests and `make gate`.
5. Report:
   - files created and changed;
   - exact commands and results;
   - public API changes;
   - remaining gaps and risks.
6. Do not commit.

Rules:

- No Python.
- Do not edit `vendor/`.
- Use Odin or bash.
- Use the caller's allocator.
- Return errors with context.
- Keep outputs deterministic.
- Update the doc that describes the change in the same work.

### Reviewer

The reviewer is independent and does not edit files.

1. Read the diff and the tests.
2. Run the gate and asset checks.
3. Test the claims with temporary probes under `/tmp/opencode`.
4. Look for:
   - wrong behavior on valid input;
   - permissive parsing;
   - path traversal and output-directory damage;
   - ownership and allocator bugs;
   - double free or use after free;
   - nondeterministic output;
   - tests that pass without running;
   - missing failure-path tests;
   - stale docs and Makefile targets.
5. Report blockers, should-fix, and nits with `file:line`, why it matters, and a
   concrete fix.
6. State whether the milestone is safe to commit.
7. Do not edit files or commit.

### Prompt templates

Use these shapes when starting a slice.

**Implementer prompt**

```text
You are implementing <slice> of milestone <M> in the repository root.
Do not commit. Read AGENTS.md, docs/guides/coding.md, and <guide> first.

CONTEXT
<what exists, which APIs to use, which files to read>

SCOPE
<exact files to add or change>

CONSTRAINTS
<non-goals, no Python, no vendor edits, allocator rules, path rules>

TESTS
<success and failure cases, commands to run>

VERIFY
make gate
<asset or game specific commands>

REPORT BACK
Files changed. Exact commands and results. API changes. Remaining gaps.
Do not commit.
```

**Reviewer prompt**

```text
You are the independent reviewer for <slice> in
the repository root. Do not modify files.

WHAT WAS DONE
<summary and files>

REVIEW FOCUS
<correctness, ownership, paths, determinism, tests, docs, gate>

REQUIRED CHECKS
Run make gate and <asset or game specific commands>.
Create temporary probes under /tmp/opencode.
Verify that new tests actually execute.

OUTPUT
Blockers, should-fix, and nits with file:line.
State exact commands and results.
State whether the slice is safe to commit.
Do not edit files or commit.
```

### Fix loop

1. Implementer fixes blockers and should-fix items.
2. Reviewer re-checks the fixes.
3. Orchestrator commits when no blockers remain.
4. A should-fix item may move to the next milestone only with a written reason
   in this plan.

### Commit policy

- One commit per milestone or sub-milestone.
- Include the tests and docs in the same commit.
- Use a short subject and a body that states what and why.
- Update this plan in the same commit.
- Do not commit `bin/`, `shots/`, or `assets/vector/report.json`.

## Required commands

Run from the repository root.

| Command | When |
|---|---|
| `make gate` | Every change |
| `make fmt` | Before commit. It must leave no diff |
| `make check-play` | When a scene, trace, or example changes |
| `make test-game GAME=examples` | When an example changes |
| `make vector-assets` | When the vector source or tool changes |
| `make check-vector` | Every vector pack change |
| `make preview-vector` | Before reviewing art |
| `make check-assets` | When the legacy pack changes |
| `make check-assets-repro` | When the legacy generator changes |
| `make test-tools` | When a tool package changes |
| `make api-index` | When a public engine API changes |
| `make SDL3=1 check` and `make SDL3=1 test` | On a machine with SDL3 |

## Reviewer checklist

- [ ] The change matches the milestone scope.
- [ ] No Python or vendor edits.
- [ ] New tests actually execute. A skipped helper must fail the test.
- [ ] Failure paths are tested.
- [ ] Paths cannot escape the pack root.
- [ ] `--out` cannot equal or contain the source pack.
- [ ] The build cannot delete the source tree.
- [ ] Allocations use the caller's allocator.
- [ ] A failed build keeps the old pack.
- [ ] JSON output is sorted and stable.
- [ ] Manifest hashes match.
- [ ] Output bytes are identical on a second build.
- [ ] `report.json` is ignored by git and the checker.
- [ ] Makefile targets and `.PHONY` are correct.
- [ ] Docs and commands match the code.
- [ ] `make gate` passes.

## Known gaps and risks

- The vector pack is not wired into a game yet.
- The legacy Python pack is still active.
- There is no rig or skeleton runtime yet.
- The rasterizer uses `f64` geometry and fixed-point coverage. Cross-platform
  byte determinism is not proven. The repro check runs on one machine.
- Pixel snapping can differ from the legacy Python art on shape boundaries.
- The atlas packer is a shelf packer. It is deterministic, not optimal.
- There is no SVG import. Sources use the JSON DSL with SVG path syntax.
- No text, filters, masks, or clip paths.
- Radial gradients need a uniform transform.
- Groups reject opacity and winding.
- There is no GUI editor.
- Music is still the legacy Python synth.
- No tracker or soundfont support yet.
- OGG determinism depends on the ffmpeg version.
- Web builds embed assets with `#load`. Watch the pack size.
- Large sheets render slowly in debug. A 1280x720 pack with 1000 shapes took
  about 0.8 seconds on the development machine.

## Next step: start M2

1. Read this plan, `AGENTS.md`, `docs/guides/coding.md`, and
   `docs/guides/vector_assets.md`.
2. Build the tools with `make build-assetc`.
3. Run `make gate` to confirm the starting state.
4. Write the M2 slice plan:
   - rig schema and parser;
   - rig compiler and compiled JSON;
   - engine skeleton runtime;
   - demo scene and art;
   - docs and previews.
5. Run the schema/parser slice first. The engine runtime depends on its output.
6. Review before the runtime starts.
7. Commit M2 only when the demo animates and the gate passes.

## Decision log

- 2026-11-10: Build 2D assets before music.
- 2026-11-10: Use a JSON DSL with SVG path syntax for vector sources.
- 2026-11-10: Keep pixel art for existing examples. Add one smooth-vector demo.
- 2026-11-10: Use a runtime skeleton in the engine, not baked frames.
- 2026-11-10: Use a tracker grid in JSON for music.
- 2026-11-10: Support SF2 first. Fetch free fonts on demand. Allow local paid
  fonts.
- 2026-11-10: Keep `ffmpeg` for OGG. Odin writes every other format.
- 2026-11-10: Use a CLI and previews. No GUI editor yet.
- 2026-11-10: M1 is the vector compiler. M3 migrates the games and removes
  Python.
- 2026-11-10: M0 and M1 are complete. M2 is next.
