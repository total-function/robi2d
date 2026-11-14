# Asset pipeline plan

Status: M0 through M6 are complete. M3 has one recorded exception: the examples
web build fails on pre-existing `core:os` imports.

This plan replaces the Python asset generator with deterministic, agent-usable
Odin tools. It covers 2D vector art, skeletal animation, and music.

The one pack is `assets/examples/`, built from `assets/src/examples/` by the
Odin `assetc` tool. Every example loads it. No Python remains in the repository
or in a Makefile target.

## Goals

- Use Odin and bash. Do not add Python.
- Keep every asset source as text under `assets/src/`.
- Make every output deterministic and checked in.
- Give agents a build, check, preview, and repair loop.
- Build 2D art from vector parts that a skeleton can animate.
- Build music with a tracker and soundfonts, not only simple oscillators.

`ffmpeg` is the only external binary. It encodes OGG music and decodes OGG
peaks for the check. Odin writes PNG, WAV, JSON, reports, and preview images.

## Current state

### Completed

| Milestone | Commit | Result |
|---|---|---|
| M0 | `b2ca361` | Odin asset library and Odin trace checker |
| M1.1 | `7810195` | Vector geometry, SVG paths, strokes, rasterizer |
| M1.2a | `6ea33f5` | Palette, vector schema, part renderer |
| M1.2b | `a3c2285` | Atlas build, manifest v2, checker, preview |
| M1 | `97939e9` | `assetc` CLI, first real vector pack, docs |
| M2 | `287a1f0` | Rig compiler, skeleton runtime, smooth-vector demo |
| M3 | `cdb408d` | One Odin-built pack, audio source, games migrated, Python removed |
| M4 | `56c3afc` | Tracker sources, stereo renderer, `trackc`, nine tracks |
| M5 | `a09d612` | SF2 parser and playback, font fetch, nine sampled tracks |
| M6.1 | `71d0abe` | SF2 and CLI hardening, doctor and fetch hash fallback |
| M6 | `a3c8a4c` | Docs, schemas, budgets, previews, cleanup |

The M4 milestone commit is `56c3afc`. The M5 milestone commit is `a09d612`.
The M6.1 commit is `71d0abe`. The M6 milestone commit is `a3c8a4c`.

### What works now

- `assetc build` compiles `.vec.json` sheets, `.rig.json` rigs, and
  `audio/audio.json` into a deterministic atlas, PNGs, an atlas descriptor,
  compiled rigs, a palette copy, a manifest v2, WAV effects, OGG music, and a
  report.
- `assetc check` verifies hashes, dimensions, alpha, palette limits, atlas
  bounds, paths, budgets, compiled rig structure, WAV and OGG headers and
  duration, and OGG peaks with `ffmpeg` when present. The budgets cap the atlas
  side, total pack size, web `#load` total, music duration, and effect
  duration.
- `assetc preview` writes a contact sheet with atlas pivots, `preview.json`,
  one pose sheet and one twelve-frame strip per compiled rig animation, and one
  waveform and spectrogram per music track.
- `docs/schemas/` holds draft 2020-12 schemas for `.vec.json`, `.rig.json`,
  `.song.json`, and `pack.json`. `docs/guides/asset_workflow.md` covers the
  build, check, preview, and repair loop, and three recipes cover a vector
  asset, a rig, and a music track.
- `trackc build` renders a `.song.json` source at 44100 Hz stereo to WAV or OGG
  and prints an analysis report. `trackc check` fails on clipping, silence, a DC
  offset, a bad row, or a missing instrument. `trackc preview` writes a waveform
  and a piano roll PNG.
- `assetc build` loads one SF2 font, checks every `sf2` preset, and records the
  font name and SHA-256 in the manifest.
- The SF2 parser rejects duplicate generators for every operator, requires the
  final `pbag` and `ibag` records and the terminal generator and modulator
  records, rejects a loop before the sample start for a looping sample mode and
  a zero sample rate, and applies the preset zone's scale tuning.
- The nine music tracks play SF2 presets from FluidR3_GM. Six of them use the GM
  drum bank. Each instrument keeps its oscillator fallback fields.
- `tools/fetch_soundfonts.sh` reads `tools/soundfonts.lock`, checks the archive
  and SF2 SHA-256 values, and writes the MIT license to the ignored
  `.tools/soundfonts` cache.
- `trackc` resolves the font from `--fallback-osc` (no font), then
  `--soundfont`, then `ROBI2D_SOUNDFONT`. A missing preset is an error when a
  font is loaded.
- `make check-tracks` checks every song source in sorted order. `make preview`
  writes the track views under `shots/assets/tracks`.
- `make assets`, `make check-assets`, `make check-assets-repro`, and
  `make preview` work without Python. `make assets` builds and checks a temp
  pack, then swaps it into place. A failed build or check leaves the old pack
  untouched.
- `make gate` includes `make check-assets` and `make check-tracks`.
- The source pack is in `assets/src/examples/`.
- The one generated pack is `assets/examples/`. Every example loads it.
- `assets/examples/shared/atlas.png` holds eight icons and a badge, the smooth
  hero parts, the bullet heaven sprites, and the trials tire.
- `bunnymark/bunny.png` is a standalone output image.
- `demo/hero.rig.json` is the compiled rig, and the skeleton demo loads it from
  the same pack.
- The palette is at the pack root. The six WAV effects are in `shared/sfx/` and
  the nine stereo OGG loops cover fifteen scenes. The Wave 4 scenes and
  Skeleton_Demo reuse the launcher loop.
- The nine music tracks are tracker sources in
  `assets/src/examples/audio/songs/`. Each song is 2 to 5 channels and 10 to 16
  seconds long. The tempo runs from 72 to 160 BPM.
- The menu background is 1280x720 and uses only palette colors.
- The old pixel art was the visual target. All eight icons match it pixel for
  pixel. The badge differs by 24 boundary pixels. The background differs by
  0.14 percent (1285 of 921600 pixels).
- `engine/skeleton.odin` loads a compiled rig from bytes. It plays one clip,
  samples rotate, translate, and scale tracks, queues events, and draws slots
  in z order.
- `Skeleton_Demo` in `game/examples` loads the pack through `#load` and animates
  the hero with bones.

### Current test counts

| Suite | Tests |
|---|---|
| Engine unit | 797 |
| Integration | 41 |
| `tools/assetlib` | 474 |
| `tools/assetc` | 14 |
| `tools/trackc` | 28 |
| `tools/check_trace` | 27 |
| Examples game | 80 |

### Key files

```text
tools/assetlib/          # build library
  geom.odin              # Vec2, Rect, Transform, Polyline
  path.odin              # SVG path parser and flattening
  stroke.odin            # stroke expansion
  raster.odin            # anti-aliased scanline rasterizer
  palette.odin           # palette parse and resolve
  vector.odin            # .vec.json schema and part render
  rig.odin               # .rig.json schema, compiler, compiled JSON
  rig_preview.odin       # pose sheets and animation strips
  asset_pack.odin        # pack.json loader
  atlas_build.odin       # deterministic shelf packer
  asset_build.odin       # build, manifest, staging swap
  asset_check.odin       # output checks and budgets
  asset_preview.odin     # contact sheet, pivot index, rig and audio views
  manifest.odin          # manifest helpers
  report.odin            # diagnostics
  png_write.odin         # deterministic PNG writer
  wav_write.odin         # PCM WAV writer
  audio.odin             # SFX synth, OGG writer, level helpers
  song.odin              # .song.json schema, parser, note helpers
  song_render.odin       # sequencer, oscillators, SF2 voices, stereo mix, WAV/OGG
  song_check.odin        # analysis, report JSON, checks
  song_preview.odin      # waveform and piano roll PNGs
  sf2.odin               # SF2 RIFF parser, presets, zones, samples
  sf2_test.odin          # synthetic font fixture and parser tests

engine/
  skeleton.odin          # compiled rig loader, pose, events, draw
  skeleton_animation.odin # track sampling and interpolation

tools/fetch_soundfonts.sh    # approved-list fetch, SHA-256, license files
tools/soundfonts.lock        # approved fonts, tab separated
tools/licenses/fluid-r3-gm.txt # MIT license text for FluidR3_GM

tools/assetc/            # pack CLI
  main.odin
  main_test.odin

tools/trackc/            # song CLI
  main.odin
  main_test.odin

assets/src/examples/     # text sources
  pack.json
  palette.json
  audio/audio.json
  audio/songs/*.song.json # nine SF2 tracker sources
  shared/atlas.vec.json
  shared/menu_background.vec.json
  bullet_heaven/atlas.vec.json
  trials/atlas.vec.json
  bunnymark/bunny.vec.json
  demo/hero.vec.json
  demo/hero.rig.json

assets/examples/         # generated pack, checked in
  manifest.json          # assets, palette, and the soundfont hash
  palette.json
  shared/atlas.png
  shared/atlas.json
  shared/menu_background.png
  shared/sfx/*.wav
  shared/music/launcher.ogg
  */music.ogg
  bunnymark/bunny.png
  demo/hero.rig.json

docs/guides/asset_workflow.md  # build, check, preview, and repair loop
docs/guides/vector_assets.md
docs/guides/music.md
docs/schemas/                  # draft 2020-12 source schemas
docs/recipes/vector_asset.md
docs/recipes/rig.md
docs/recipes/music_track.md
docs/recipes/skeleton.md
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
| M4 | Tracker core, complete | Music tracks render from `.song.json` |
| M5 | SF2 instruments, complete | Free SF2 tracks render and check |
| M6 | Docs and hardening | A new contributor can follow one guide |

---

## M2: Rig compiler and skeleton runtime

**Status:** Complete. The rig compiler, compiled rig JSON, skeleton runtime,
pose previews, demo scene, and recipe are in. `make gate`,
`make test-game GAME=examples`, `make check-play`, and the asset checks pass.
The runtime supports one active clip. Mesh deformation, IK, skins, attachment
swapping, crossfade, and a GUI editor stay out.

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

**Status:** Complete, with one recorded exception. One shared atlas holds the
icons, badge, hero, bullet heaven sprites, and tire. The audio source is
`audio/audio.json` with a temporary Odin synth. No Python remains. The
milestone commit is `cdb408d`.

**Known gap:** The examples web build fails at HEAD and on the M3 tree with
`core:os is unsupported on js/wasm` from `game/examples/main.odin` and
`game/examples/example_play.odin`. The imports are pre-existing. Headless builds
work, and M3 does not change the web build code.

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
- Headless builds still work. The examples web build has the pre-existing
  `core:os` gap named above, and M3 does not change that code.
- Pack size and web `#load` size stay within budget.

**Risks**

- The pixel art may drift from the legacy look. Keep a visual diff.
- The web build embeds assets with `#load`. Watch the size.
- The temporary Odin synth is throwaway work for M4.

### M3 slice plan

The new pack builds into `assets/examples/`. The games keep the same asset
paths, so `#load` paths and fallbacks stay in place. The source pack stays at
`assets/src/examples/`. `assets/vector/` is removed.

One shared atlas holds the icons, badge, hero, bullet heaven sprites, and the
trials tire. This avoids a multi-atlas schema. Bullet heaven and trials load the
shared atlas through their existing atlas helpers. The bunnymark bunny stays a
standalone image because the scene draws a single texture.

The temporary audio source is `assets/src/examples/audio/audio.json`. It names
the six effects and the nine music tracks. The synth tables live in
`tools/assetlib/audio.odin` until M4 replaces them with `.song.json`.

| Slice | Scope | Owned files |
|---|---|---|
| S1 | Audio source, pack audio config, synth core | `assets/src/examples/audio/audio.json`, `assets/src/examples/pack.json`, `tools/assetlib/audio.odin`, `audio_test.odin`, `asset_pack.odin`, `asset_pack_test.odin` |
| S2 | Vector sources for the remaining art | `assets/src/examples/bullet_heaven/atlas.vec.json`, `trials/atlas.vec.json`, `bunnymark/bunny.vec.json`, `assets/src/examples/pack.json` |
| S3 | Audio build, manifest audio fields, `--root` | `tools/assetlib/asset_build.odin`, `asset_build_test.odin`, `tools/assetc/main.odin`, `main_test.odin` |
| S4 | WAV and OGG checks | `tools/assetlib/asset_check.odin`, `asset_check_test.odin` |
| S5 | Audio preview views | `tools/assetlib/asset_preview.odin`, `asset_preview_test.odin` |
| S6 | Game migration to the new pack | `game/examples/example_assets.odin`, `bullet_heaven_scene.odin`, `trials_scene.odin`, `example_shell_pause.odin`, `example_test.odin` |
| S7 | Targets, docs, Python removal, pack cleanup | `Makefile`, `.gitignore`, `tools/assets/`, `assets/vector/`, `README.md`, `assets/examples/README.md`, `assets/src/examples/README.md`, `docs/guides/vector_assets.md`, `docs/recipes/skeleton.md`, `docs/examples/README.md`, this plan |

S1 runs first because S3 needs the audio API. S2 to S5 run in parallel because
their files do not overlap. The pack is built into `assets/examples/` after S2
to S5. S6 runs after that build. S7 runs after S6 so its gate sees one migrated
tree.

Audio manifest fields match the legacy shape: `sample_rate`, `channels`,
`duration`, `tolerance`, and `peak`. The build normalizes each track to a 0.6
peak before writing. OGG keeps `ffmpeg`, a fixed serial, and corrected page
CRCs. The fixed serial and CRCs are not enough to make the bytes identical
across `ffmpeg` or libvorbis versions. The bytes depend on the encoder version,
so the repro check runs on one machine.

`make check-assets` verifies WAV and OGG headers and duration. It also decodes
each OGG with `ffmpeg` to check the peak. A missing `ffmpeg` adds a warning and
skips only the level check.

`assetc build --root <path>` overrides the manifest `root` field so
`check-assets-repro` can build into a temporary directory and diff every file.

---

## M4: Tracker core

**Status:** Complete. `.song.json` sources parse and render at 44100 Hz stereo
through `tools/assetlib/song.odin` and `song_render.odin`. `trackc build`,
`check`, and `preview` are in. Nine sources replace the temporary M3 synth
loops. `make check-tracks` is in the gate, and `make preview` writes the track
views. M4 parsed `sf2` instruments with the oscillator fallback. M5 added
sampled playback. The milestone commit is `56c3afc`.

**Goal:** Write music as a text tracker and render it deterministically.

**Source format**

`.song.json` with channels, orders, patterns, instruments, and tracker rows.

```json
{
  "version": 1,
  "bpm": 96,
  "rows_per_beat": 2,
  "instruments": [
    {"id": "lead", "kind": "osc", "wave": "saw", "volume": 0.4, "pan": 0.1}
  ],
  "channels": [{"name": "lead", "instrument": "lead"}],
  "orders": ["a", "a", "b"],
  "patterns": {
    "a": [["C-4 .. 40", "..."], ["D-4 .. ..", "..."]],
    "b": [["E-4 .. ..", "..."], ["...", "..."]]
  }
}
```

**Key files**

- `tools/assetlib/song.odin` and `song_test.odin`: schema, parser, note helpers.
- `tools/assetlib/song_render.odin` and `song_render_test.odin`: sequencer,
  oscillators, stereo mix, WAV and OGG write.
- `tools/assetlib/song_check.odin` and `song_check_test.odin`: analysis, report
  JSON, checks.
- `tools/assetlib/song_preview.odin` and `song_preview_test.odin`: waveform and
  piano roll PNGs.
- `tools/trackc/`: CLI and tests.
- `assets/src/examples/audio/songs/`: nine song sources.
- `docs/guides/music.md`: format, commands, and repair loop.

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

- Nine example tracks render from `.song.json`. They are 2 to 5 channels and 10
  to 16 seconds long.
- The same source renders identical samples on a second run. A written OGG is
  identical on one machine with the same `ffmpeg`/libvorbis version.
- Checks catch clipping, silence, a DC offset, bad rows, and missing
  instruments. `trackc check` exits 1 on each.
- `make check-tracks` checks every source in sorted order and stops on the first
  bad song.
- `make gate` and the asset checks pass.
- `make preview` writes one waveform and one piano roll per song under
  `shots/assets/tracks`.

**Do not include**

- SF2 playback yet.
- Real-time tracker playback in the engine.
- A GUI tracker.

---

## M5: SF2 instruments

**Status:** Complete. The SF2 parser, sampled playback, font fetch, manifest
hash, and the nine converted songs are in. `make gate`, `make assets`,
`make check-assets`, `make check-assets-repro`, `make check-tracks`, and
`make preview` pass with the font. The milestone commit is `a09d612`.

The font holds 189 presets, 193 instruments, 1418 samples, 949 preset zones,
and 2641 instrument zones.

**Key files**

- `tools/assetlib/sf2.odin` and `sf2_test.odin`: RIFF/SF2 parser, presets,
  zones, samples, and a synthetic font fixture.
- `tools/assetlib/song_render.odin` and `song_render_test.odin`: SF2 voice
  playback beside the oscillator fallback.
- `tools/assetlib/manifest.odin` and `manifest_test.odin`: the `soundfont`
  object with the font name, SHA-256, and license.
- `tools/fetch_soundfonts.sh`, `tools/soundfonts.lock`, and
  `tools/licenses/fluid-r3-gm.txt`: the approved list, the hash check, and the
  MIT license text.
- `assets/src/examples/audio/songs/*.song.json`: nine SF2 sources.
- `docs/guides/music.md`: the SF2 section, commands, and limits.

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
- `make assets` needs only the cached font. `make gate` works without it.
- Checks cover format, peak, clipping, and silence.

**Risks handled**

- SF2 parsing and envelopes were the largest audio task. The parser and voice
  tests cover both, and the font plays.
- Licenses are recorded in `tools/licenses/`, and the bank stays out of git.
- OGG output still depends on the `ffmpeg` version.

---

## M6: Docs and hardening

**Status:** Complete. M6.1 is commit `71d0abe`. M6.2 is the milestone commit.

**Goal:** Make the pipeline easy to continue and hard to break.

**Slices**

M6.1 is pipeline hardening. M6.2 is docs, schemas, budgets, previews, and
cleanup.

1. **SF2 parser hardening**: reject duplicate generators for every operator,
   require the final `pbag` and `ibag` terminator, reject a loop that starts
   before the sample in a looping mode, reject `sample_rate == 0`, and apply the
   preset zone's `scale_tuning`. Add synthetic-font tests, then run the real
   font and `make assets`.
2. **Tracker CLI flag validation**: reject contradictory flags and clone the
   `ROBI2D_SOUNDFONT` base name with the caller's allocator.
3. **Doctor hash-tool fallback**: report a missing hash tool instead of a
   missing font.

The backlog has one checkbox per item under "Asset pipeline hardening". The
SF2 feature gaps stay trigger-based in the backlog and are not part of M6. Pick
one only when a song or font needs it.

**Scope**

- JSON schemas for `.vec.json`, `.rig.json`, `.song.json`, and `pack.json`.
- Short recipes for a vector asset, a rig, and a music track.
- One agent guide that covers build, check, preview, and repair.
- Budget checks for atlas size, pack size, web `#load` size, and audio duration.
- More previews: pivot marks and animation strips.
- Remove stale legacy docs and Makefile targets.
- Update `docs/plans/roadmap.md` and `docs/plans/backlog.md`.
- Record performance numbers and known limits.

**Acceptance**

- A new contributor can build the pack by following one guide.
- All gate and asset checks pass from a clean checkout.
- The plan and backlog match the code.

**Results**

- The tracked pack is 2,010,787 bytes. The ignored `report.json` adds 500
  bytes. The web `#load` total is 1,993,896 bytes of the 4 MiB budget. The
  longest music track is 16 s and the longest effect is 0.4 s.
- On the development machine, `make assets` takes about 39 s,
  `make check-assets` takes about 8 s, and `make preview` takes about 69 s.
  These are warm runs with the font cached.
- The Makefile has no stale legacy target. `make preview` now removes old pose
  and strip images, so a deleted animation leaves no stale file.
- The M5 Python pilot notes moved to `docs/archive/asset_lessons.md`. The
  current loop is `docs/guides/asset_workflow.md`.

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
- Do not commit `bin/`, `shots/`, or `assets/examples/report.json`.

## Required commands

Run from the repository root.

| Command | When |
|---|---|
| `make gate` | Every change |
| `make fmt` | Before commit. It must leave no diff |
| `make check-play` | When a scene, trace, or example changes |
| `make test-game GAME=examples` | When an example changes |
| `make assets` | When the asset source or tool changes |
| `make check-assets` | Every asset pack change |
| `make check-assets-repro` | When the generator changes |
| `make check-tracks` | When a song source or the song renderer changes |
| `make preview` | Before reviewing art or audio |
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

- The skeleton runtime has one active clip. There is no crossfade, mesh
  deformation, IK, skin, or attachment swapping.
- The rig parser reads compiled JSON. There is no visual rig editor.
- The rasterizer uses `f64` geometry and fixed-point coverage. Cross-platform
  byte determinism is not proven. The repro check runs on one machine.
- Pixel snapping can differ from the old pixel art on shape boundaries.
- The atlas packer is a shelf packer. It is deterministic, not optimal.
- There is no SVG import. Sources use the JSON DSL with SVG path syntax.
- No text, filters, masks, or clip paths.
- Radial gradients need a uniform transform.
- Groups reject opacity and winding.
- There is no GUI editor.
- The SF2 renderer ignores modulators and filter generators. A font that relies
  on them sounds simpler than in a full synth.
- The parser cannot tell an absent preset scale tuning from an explicit 100, so
  both add nothing. The approved font uses -50, so this does not affect it.
- A stereo-linked SF2 sample plays as mono. The right half is not read.
- SF2 velocity is fixed at 100, and a song channel is monophonic. One note
  starts at most 8 sampled voices.
- The font fetch needs the network unless a standard system path already holds
  the file. The bank is never committed.
- The oscillator fallback shares `volume` with the sampled path. A volume that
  suits the font can clip the fallback, so the songs are tuned so both paths
  pass `trackc check`.
- There is no real-time tracker playback in the engine and no GUI tracker.
- Every song cell field is two decimal digits, so the effects stop at `V64`,
  `P99`, `C99`, and `D15`.
- The renderer has no song duration cap. A pack OGG is capped at 20 s by
  `assetc check`.
- OGG output and the OGG peak check depend on `ffmpeg`. The OGG bytes depend on
  the `ffmpeg` and libvorbis version even with the fixed serial and CRCs. The
  pack is reproducible on one machine with the same Odin tool and the same
  `ffmpeg`/libvorbis version. A WAV render does not depend on `ffmpeg`. A
  missing `ffmpeg` adds a warning and skips only the peak check.
- The examples web build fails on pre-existing `core:os` imports in
  `game/examples/main.odin` and `game/examples/example_play.odin`. Headless
  builds work. M3 does not change that code.
- The shared atlas is loaded twice in the examples: once with `Point` for pixel
  sprites and once with `Linear` for the smooth hero.
- A compiled rig has no trigger. The runtime plays one named clip.
- Rig strip file names are flat. Two rig and animation pairs can collide if the
  names split differently on underscores. The current pack has one rig.
- Web builds embed assets with `#load`. Watch the pack size.
- Large sheets render slowly in debug. A 1280x720 pack with 1000 shapes took
  about 0.8 seconds on the development machine.

## Next step: keep the pipeline green

The asset pipeline plan is complete. Further work is trigger-based.

1. Run `make gate`, `make check-assets-repro`, and `make check-tracks` after an
   asset source or tool change.
2. Run `make preview` before reviewing art or audio. Look at
   `shots/assets/sprites.png`, the rig pose and strip images, and the track
   views.
3. Pick an SF2 feature gap from `docs/plans/backlog.md` only when a song or font
   needs it.
4. Update `docs/guides/asset_workflow.md`, `docs/guides/vector_assets.md`, or
   `docs/guides/music.md` when the loop, a source format, or a budget changes.
5. Keep the schemas in `docs/schemas/` aligned with the Odin parsers.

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
- 2026-11-11: M2 is complete. A compiled rig holds resolved bone indices and
  atlas tile rects. The runtime plays one clip and queues events. The demo is
  the first game that loads the vector pack.
- 2026-11-11: Rig previews show five poses of the first animation. They are a
  review aid, not a renderer for the runtime.
- 2026-11-11: The skeleton runtime keeps one active clip. Crossfade, mesh
  deformation, IK, skins, and attachment swapping stay out of M2.
- 2026-11-12: M3 keeps the pack at `assets/examples/` and the source at
  `assets/src/examples/`. The games keep their asset paths, so `#load` paths and
  fallbacks stay in place.
- 2026-11-12: M3 uses one shared atlas for the icons, badge, hero, bullet heaven
  sprites, and tire. Bunnymark keeps a standalone image because the scene draws
  one texture. This avoids a multi-atlas schema.
- 2026-11-12: M3 audio comes from `audio/audio.json` with a temporary Odin synth.
  M4 replaces the synth tables with `.song.json` tracks.
- 2026-11-12: The build preserves an existing `assets/examples/README.md`. The
  generated files are replaced, but the human README stays.
- 2026-11-12: `make check-assets` decodes OGG peaks when `ffmpeg` is present. A
  missing `ffmpeg` adds a warning and skips only that check.
- 2026-11-12: `make assets` builds and checks a temp pack before replacing
  `assets/examples/`. A failed build or check keeps the old pack. The build
  still preserves the checked-in `README.md`.
- 2026-11-12: M3 is complete with one recorded exception. The examples web
  build fails on pre-existing `core:os` imports. M3 does not change that code,
  and the split is a backlog item.
- 2026-11-12: The pack is reproducible on one machine with the same Odin tool
  and the same `ffmpeg`/libvorbis version. A fixed OGG serial and CRCs do not
  make bytes identical across encoder versions.
- 2026-11-12: M3 commit `cdb408d`. M4 is next.
- 2026-11-13: M4 is complete. `.song.json` tracker sources render at 44100 Hz
  stereo, and `trackc build`, `check`, and `preview` replace the temporary M3
  synth loops. M4 commit `56c3afc`. M5 is next.
- 2026-11-13: A song cell holds `NOTE INST VOL` or `NOTE INST VOL EFFECT`. The
  note is `[A-G][-#][0-8]`, `...` is empty, and `OFF` releases the note. Every
  number is two decimal digits. The effects are `Vnn`, `Pnn`, `Cnn`, and `Dnn`.
- 2026-11-13: An `sf2` instrument parsed and rendered with the oscillator
  fallback in M4. M5 replaced that with sampled playback and removed the
  per-song warning.
- 2026-11-13: Music renders at 44100 Hz stereo while SFX stay 22050 Hz mono. The
  effect rate in `audio/audio.json` does not apply to music.
- 2026-11-14: M5 is complete. The nine songs play SF2 presets, and the sampled
  mix passes `trackc check` with the font. M5 commit `a09d612`. M6 is next.
- 2026-11-14: FluidR3_GM is the approved MIT font. `tools/soundfonts.lock`
  records the archive and SF2 SHA-256 values, and
  `tools/licenses/fluid-r3-gm.txt` holds the license text.
- 2026-11-14: The font is fetched to `.tools/soundfonts` and never committed.
  `make soundfonts` links a standard system copy or downloads the Debian
  archive.
- 2026-11-14: The manifest records the font name, SHA-256, and license.
  `bin/assetc check --soundfont` verifies the file against that hash.
- 2026-11-14: The oscillator fallback stays. Every `sf2` instrument keeps its
  wave and envelope fields, and `--fallback-osc` builds a pack without a font.
- 2026-11-14: Drum channels use bank 128 program 0 and GM drum keys. A channel
  plays one drum per row, because a channel is monophonic.
- 2026-11-14: The launcher, factory, and RTS pad channels use program 94 (Halo
  Pad) instead of 89 (Warm Pad), because the 89 samples carry a DC offset.
- 2026-11-14: M6 runs M6.1 pipeline hardening first, then M6.2 docs and
  schemas. The backlog has one checkbox for the SF2 parser, one for tracker
  CLI flags, and one for the doctor hash tool. SF2 feature gaps stay
  trigger-based and are not part of M6.
- 2026-11-14: M6.1 is complete. The SF2 parser rejects duplicates for every
  operator, requires the final bag and terminal records, rejects a loop before
  the sample start and a zero rate, and adds the preset scale tuning with the
  SF2 additive rule. M6.1 commit `71d0abe`.
- 2026-11-14: The web `#load` budget sums the listed PNG, JSON, WAV, and OGG
  files. The examples embed most of them, including every PNG, music OGG, and
  the compiled rig. The limit is 4 MiB. Music OGG files cap at 20 s and effect
  WAV files at 1.0 s.
- 2026-11-14: `preview.json` records an atlas pivot only for a tile. A
  standalone image has no pivot field. Each compiled rig keeps its five-pose
  sheet and gains one twelve-frame strip per animation.
- 2026-11-14: M6 is complete. The source schemas, recipes, workflow guide,
  budgets, previews, and docs cleanup are in. M6 commit `a3c8a4c`. The M5
  pilot notes moved to `docs/archive/asset_lessons.md`.
