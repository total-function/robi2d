# Skeleton recipe

Goal: animate vector art parts with bones at run time.

A rig has three pieces. The source file `.rig.json` is text you edit. The
compiler turns it into a compiled rig JSON in the pack. The engine runtime loads
those bytes and draws the parts.

The runtime has no mesh deformation, skins, or attachment swapping. One part
binds to one bone. A scene can aim a two-bone chain at a target with
`skeleton_ik_two_bone`; see section 7.

## 1. Edit the source rig

The source rig lives under the vector pack source,
`assets/examples/source/sprites/hero.rig.json`. Every path in it is pack-relative.

The snippet below is a minimal rig. The demo uses the full
`assets/examples/source/sprites/hero.rig.json`, which has 11 bones and 11 slots.

```json
{
  "version": 1,
  "name": "hero",
  "art": "sprites/hero.vec.json",
  "output": "sprites/hero.rig.json",
  "bones": [
    {"name": "root"},
    {"name": "chest", "parent": "root", "offset": [0, -18], "length": 18},
    {"name": "arm", "parent": "chest", "offset": [12, -4], "length": 24}
  ],
  "slots": [
    {"part": "body", "bone": "chest", "z": 2},
    {"part": "arm", "bone": "arm", "z": 4}
  ],
  "animations": {
    "wave": {
      "duration": 1.0,
      "loop": true,
      "tracks": {
        "arm": {
          "rotate": [
            {"time": 0, "value": 0},
            {"time": 0.5, "value": -40},
            {"time": 1, "value": 0}
          ]
        }
      },
      "events": [{"time": 0.5, "name": "swish"}]
    }
  }
}
```

- `art` names an atlas sheet in the same pack. A sheet with an `output` image
  has no atlas tiles, so a rig cannot use it.
- A slot `part` is a part name from that sheet. A slot `bone` is a bone name.
- `z` sets the draw order. A lower z draws first.
- Rotation keys are in degrees. Translate values are in pixels.
- Slots are compiled in draw order: ascending `z`, then source order.
- The full schema is in `docs/guides/vector_assets.md`.

## 2. Compile the rig

Run these commands from the repo root:

```sh
make assets
make preview
```

`make assets` builds `bin/assetc`, writes the pack, and checks it. The compiled
rig lands at its source `output` path, here `assets/examples/pack/sprites/hero.rig.json`.
The pack manifest lists it with `"type": "json"`.

`make preview` writes `shots/assets/hero_poses.png` and
`shots/assets/hero_wave_strip.png`. The pose sheet shows five poses across the
first animation. The strip shows twelve frames across the full animation. Look
at both before a commit.

You can run the compiler directly after `make build-assetc`:

```sh
# Use the path your system package installs.
SOUNDFONT=/usr/share/soundfonts/FluidR3_GM.sf2
bin/assetc build --source assets/examples/source --out assets/examples/pack --root assets/examples/pack \
  --soundfont "$SOUNDFONT" --soundfont-license MIT
bin/assetc check --pack assets/examples/pack --soundfont "$SOUNDFONT"
```

Use `--fallback-osc` instead of the two soundfont flags when the font is not
available.

Do not edit `assets/examples/pack/` by hand. It is generated output.

A compiled rig looks like this:

```json
{
  "version": 1,
  "name": "hero",
  "atlas": "sprites/atlas.png",
  "bones": [
    {"name": "root", "parent": -1, "offset": [0.0, 0.0], "rotation": 0.0,
     "scale": [1.0, 1.0], "length": 0.0}
  ],
  "slots": [
    {"part": "body", "bone": 1, "offset": [0.0, 0.0], "rotation": 0.0,
     "scale": [1.0, 1.0], "z": 2,
     "tile": {"source": [2, 2, 56, 76], "origin": [28.0, 40.0]}}
  ],
  "animations": [
    {"name": "wave", "duration": 1.0, "loop": true,
     "tracks": [{"bone": 3, "rotate": [{"time": 0.0, "value": 0.0}]}],
     "events": [{"time": 0.5, "name": "swish"}]}
  ]
}
```

The compiled form replaces names with indices. `tile.source` is the atlas pixel
rect. `tile.origin` is the pivot in atlas pixels. The `atlas` field names the
image, but the runtime does not load it. The snippet leaves out the other bones,
slots, and track keys, so indices may point past the shown arrays.

## 3. Embed the bytes

Web builds cannot read files at run time, so embed both the rig and its atlas
with `#load`. Add the paths to the game asset switch:

```odin
EXAMPLE_SHARED_ATLAS_IMAGE :: "assets/examples/pack/sprites/atlas.png"
EXAMPLE_SKELETON_RIG :: "assets/examples/pack/sprites/hero.rig.json"

case EXAMPLE_SHARED_ATLAS_IMAGE:
	return #load("../../assets/examples/pack/sprites/atlas.png"), true
case EXAMPLE_SKELETON_RIG:
	return #load("../../assets/examples/pack/sprites/hero.rig.json"), true
```

`#load` returns `[]u8`. The caller owns the texture and the skeleton.

## 4. Load, play, and update

Load the rig with the scene allocator. The scene frees it in `scene_destroy`.

```odin
bytes, found := example_asset_bytes(EXAMPLE_SKELETON_RIG)
if !found {
	engine.logger_warnf("skeleton demo: cannot read %s", EXAMPLE_SKELETON_RIG)
	return
}
skeleton, err := engine.skeleton_load_from_bytes(bytes, allocator)
if err != .None {
	engine.logger_warnf("skeleton demo: %s", engine.skeleton_error_string(err))
	return
}
if !engine.skeleton_play(&skeleton, "wave") {
	engine.logger_warnf("skeleton demo: clip is missing")
}
```

`scene_destroy` calls `engine.skeleton_destroy(&scene.skeleton)`. That frees
every string and slice. It is safe to call twice, and a zero skeleton is valid.

Advance the clip each frame. Clamp the delta so a long frame does not jump:

```odin
delta_time := min(engine_state.time.delta, 1.0 / 30.0)
engine.skeleton_update(&skeleton, delta_time)
```

A non-positive delta does nothing. A stopped clip does nothing.

These getters read the current state:

| Call | Result |
|---|---|
| `skeleton_time` | Clip position in seconds |
| `skeleton_is_playing` | True while updates advance the clip |
| `skeleton_is_finished` | True after a non-loop clip reaches its duration |
| `skeleton_slot_count` | Number of draw slots |
| `skeleton_bone_count` | Number of bones |
| `skeleton_bone_world_transform` | World position, rotation, and scale of one bone |

`skeleton_play` resets time to 0 and clears queued events. `skeleton_stop` stops
playback and rewinds the pose to time 0.

## 5. Poll events

An animation may carry named events. Poll every event after each update:

```odin
for {
	event, found := engine.skeleton_poll_event(&skeleton)
	if !found {
		break
	}
	engine.logger_infof("skeleton demo: %q at %.2f s", event.name, event.time)
}
```

Event rules:

- `skeleton_play` queues the events at time 0.
- Each update queues the events crossed in `(previous_time, current_time]`.
- A loop restart queues the next cycle's time-0 event, then the crossed events.
- Each queued event returns once, in time order.
- A non-loop clip queues events up to and including `duration`.
- One update queues at most 64 loop cycles. A larger delta sets the time with a
  modulo and drops the extra cycles.

## 6. Draw

Draw between `camera_begin` and `camera_end`, so the position is in world space.
Pass the atlas texture that the rig tiles come from:

```odin
engine.camera_begin(engine_state.camera)
engine.skeleton_draw(&skeleton, atlas_texture, {0, 150})
engine.camera_end()
```

`position` is added to every slot world position. The tile pivot is the rotation
point. Tint multiplies the slot colors.

Pass `flip_x = true` to mirror the pose around `position`. The demo sets it from
the walk direction, so the hero faces the way it moves. The mirror flips each
slot x, the pivot, the tile, and the rotation together.

Set a `Linear` filter on a smooth atlas. Set `Point` on pixel art. A zero texture
draws nothing, and a slot with a zero tile size is skipped.

Draw order is fixed. The scene draws slots in compiled order, already sorted by
`z`, then source order. Do not reorder slots in the scene.

## 7. Aim a two-bone chain

`skeleton_ik_two_bone` aims a two-bone chain at a target in skeleton space. Add
a child bone to the first bone, then call the solver after `skeleton_update` and
before `skeleton_draw`:

```odin
if engine.skeleton_ik_two_bone(&skeleton, arm_bone, forearm_bone, target - draw_position) {
	// the pose is now solved
}
```

Skeleton space is the same space as the pose and the `skeleton_draw` position
offset. To aim at a world point, subtract the draw position from it first.

The solver measures the first segment from the upper bone origin to the lower
bone origin. The lower bone `length` is the second segment. A bone points along
local +y, so the part art should extend down from its pivot. A target beyond the
chain reach clamps to the reach, and a target at the bone origin returns false
without a change.

Find the two bone indices by walking `skeleton.bones` and comparing `name`. The
compiled rig keeps the source bone order.

`bend_sign` picks the elbow side. `weight` blends from the sampled clip pose (0)
to the solved pose (1), so a scene can fade IK in after a slash or a hit. For
the sword arm, pass the blade length back from the mouse so the tip lands near
the cursor.

The next `skeleton_update` samples the clip again and replaces the IK rotations.
Call the solver every frame after the update. The solver writes only the two
bone rotations, so the other bones keep the clip pose.

## 8. Run the demo

The demo scene is `game/examples/skeleton_demo_scene.odin` and its id is
`Skeleton_Demo`. It loads the shared atlas from `assets/examples/pack` once in the
shared assets and loads the rig per scene.

The hero holds a sword. It has upper and lower arms and legs, and the head faces
the way it moves. `A`/`D`, the left/right arrows, or the left stick/D-pad move it
across the stage, and the hero faces the way it moves. The scene plays `walk`
while the hero moves and `idle` while it stands. The mouse or the right stick
aims the sword arm through `skeleton_ik_two_bone`, with the blade tip near the
cursor. Moving the mouse takes over from the stick. `Space`, `J`, gamepad `A`, or
gamepad `X` plays the one-shot `slash` clip, and `R` or `LB` returns the hero to
the center mark. The scene
clamps the delta, counts events, and plays a sound on the `slash` event. The HUD
shows the clip name, time, position, slot count, event count, and the Slash,
Reset, and Back to launcher buttons. When the rig or atlas is missing, it shows a
fallback marker instead of the slot count.

If the rig or the atlas texture is missing, the scene draws a simple shape
fallback that still animates. The demo never crashes on a missing pack.

Run it on the desktop:

```sh
make run ARGS="--example Skeleton_Demo"
```

Run it headless, with the nil platform:

```sh
make headless GAME=examples ARGS="--example Skeleton_Demo --frames 120"
```

A headless run uses the null renderer, so draw calls are no-ops. The rig still
parses, and the scripted play trace reports 11 slots.

Play the scenario and check the trace:

```sh
make play SCENARIO=skeleton_demo
make check-play
```

The scenario is `game/examples/scenarios/skeleton_demo.json`. It holds `D` for
90 frames, releases it, then presses `Space`. It runs 120 frames and expects at
least 11 slots, a clip time of 0.5 s, and an x of 40 or more. A trace line
records `time` from `skeleton_time`, `count` from `skeleton_slot_count`,
`finished` from `skeleton_is_finished`, and `x`/`y` from the hero position.

Run the examples tests:

```sh
make test-game GAME=examples
make gate
```

## Web and headless notes

- `#load` embeds the rig and the atlas, so the web build reads no files.
- The runtime parses JSON bytes and allocates through the caller's allocator.
- A failed texture load leaves a zero texture, so check the load result and use a
  fallback. The null renderer still returns nonzero handles.
- A missing or invalid rig returns an error. The scene logs a warning and keeps
  running with shapes.

## See also

- `docs/guides/vector_assets.md`: the rig source schema, the compiled format, and
  the compiler commands.
- `docs/examples/README.md`: the examples launcher and the scenario runner.
