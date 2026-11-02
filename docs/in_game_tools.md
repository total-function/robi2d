# In-Game Tools

> Status tracking for developer tooling that runs inside the game itself: debug
> overlays, inspection, asset preview, and input/state introspection — rendered by
> the existing UI system over the live game.

## Legend

- `[x]` — implemented
- `[ ]` — planned
- `[~]` — in progress

---

## Completed

- [x] **Stats HUD** — `test_ui_stats`: frame time, fps, UI command drops,
  bullet pool usage, particle pool usage, camera state, and mouse world
  position. It sits in the tabbed tools panel.
- [x] **Controls / scene-control window** — `test_ui_camera`: camera mode
  buttons, reset, and scene switch.
- [x] **Settings toggles** — `test_ui_settings`: fullscreen, mute, show-hitboxes,
  audio buses, difficulty, control bindings, and resolution.
- [x] **Progress bars** — pool / HP / power readouts.
- [x] **Widget demos** — `test_ui_widgets`: tab bar, resolution dropdown (live
  screen resize), listbox, modal, toast, tooltip, and image preview.
- [x] These live in `game/game_test/` as the dogfood surface; promotion to reusable
  engine-backed tools is below.

---

## High priority

### Debug overlay (F12 toggle)

- [x] Uniform, toggleable overlay consolidating the Stats HUD: FPS, frame time,
  camera (zoom/rotation/target), mouse world/screen pos, screen size, and the
  UI command drop count. Lives in `game/game_test/debug_overlay.odin`.
- [x] `Stats`, `Events`, and `Inspector` tabs, so only one section is drawn at a
  time and the panel stays short. The panel follows a window resize and sits at
  the top right.
- [x] Rolling event log with a two second minimum visible time. Consecutive
  events of one kind collapse into a row with a count, so a held key or a wheel
  spin stays readable. Mouse and touch moves are skipped; the stats block shows
  the live mouse position.
- [x] The five input-layer states (active or blocked).

### UI inspector overlay (hover-to-inspect)

- [x] Hover a UI widget to read its id, kind, rect, and focus state. The panel
  keeps the last widget seen, so moving the mouse onto the panel does not clear
  it. There is no click-to-pin, so inspecting never activates a widget.
- [x] The panel is anchored at the top right, so it does not cover the tools
  panel on the left. It stays inside a small window.
- [x] Engine side: `UI_Widget_Kind` and `UI_Context.inspect_id`,
  `inspect_kind`, `inspect_rect`, recorded by `_ui_update_control` and cleared
  each frame by `_ui_begin`.
- [ ] Highlight outline around the hovered widget and color role display.

### World / hitbox visualizer

- [ ] "Show Hitboxes" toggle extend to a proper visualizer:
- [ ] Grid map cells, camera world rect, object-pool AABBs, collision pairs.
- [ ] Draw-call / batch flush count exposed where the engine tracks it.

### Asset hot-reload + preview

- [ ] File watcher → reload textures / atlas / shaders / audio on disk change
  (engine-side reload tracked in `engine_improvements.md` → "Asset hot-reload").
- [ ] Inline preview thumbnails in a panel via `ui_image`.

### Input debug panel

- [ ] Live raw state: keyboard / mouse / gamepad query results per frame.
- [ ] Rolling event log (last N `Event`s with timestamps), for replay of input bugs.

### Scene / pool introspection

- [ ] Scene list, force-switch, current scene arena usage.
- [ ] Object pool capacity vs length counters (already partly in Stats HUD).

---

## Medium priority

### Per-frame perf panel

- [ ] In-game histograms: frame time over last N frames, arena pressure, pool caps.
- [ ] Watch-list: arbitrary engine values registerable from game code.

### Screenshot & capture

- [ ] F-key screenshot to disk (docs / bug reports).
- [ ] Brief GIF / frame-sequence capture to attach to issues.

### Runtime rebindable input + editor UI

- [x] Action mapping layer and an in-game rebind window. The Settings tab has a
  Controls group with capture, conflict warning, Save, Load, and Reset. The demo
  writes `input_bindings.txt`.

### State save / replay

- [x] Demo settings file. The Settings tab has a Save Settings button, and the
  demo loads `settings.json` at the repo root at startup and saves it at
  shutdown. Audio, UI, graphics, and window values use the versioned save
  format in `engine/save.odin`. Bindings keep their own file and text format.
- [ ] Serialize the game's shared state to disk for repro; requires a seeded RNG
  first (tracked in `engine_improvements.md` → "Random number generator").

---

## Low priority

### Template / codegen scripts

- [ ] `tools/generate_game.odin`, `make new GAME=<name>` (from `llm_improvements.md`).
- [ ] These serve opencode too — scaffolding stays code, not editor UI.