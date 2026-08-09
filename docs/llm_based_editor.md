# LLM-Based Editor

> Status tracking for the `robiscript` bytecode VM language and the LLM-based editor: an Odin-built, robi2d-specific editor with text editing, filesystem tree, LLM harness, and live game view, enabling hot-reloadable gameplay scripting for native and web (`TARGET=web`) targets.

> **Workflow (daily loop):** write robiscript → auto-compile + hot-reload → play in the Live game view → read the Console → click-to-inspect objects / script state → fix → repeat. The LLM harness rides the same loop (error → fix → green), and the debugger / profiler pause on the Live view.

## Legend

- `[x]` — implemented
- `[ ]` — planned
- `[~]` — in progress

---

## Completed

> Input model (keymap / bindings) is handled in a separate doc and treated as done here.

---

## Critical bugs

_(reserved)_

---

## High priority

### robiscript language

Odin-like but simpler. Sandboxed, statically typed, value semantics. Gameplay-logic only; shaders are explicitly out of scope.

- [ ] **Odin subset** — procs, structs, unions, enums, fields, operators, control flow, basic builtins.
- [ ] **No advanced features** — no generics, no raw pointers, no reflection, no macros, no custom allocators.
- [ ] **Sandboxed** — bounds-checked indexing, deterministic math, call-depth and instruction limits.
- [ ] **Allocation discipline** — the VM only allocates through the engine's arenas (frame / scene / game) passed in by the host. No internal allocator, no heap of its own.
- [ ] **Import surface** — can only call public engine procs (see Host↔script ABI below).
- [ ] **Full spec** — language reference lives in a dedicated `docs/robiscript_lang.md`.

### Bytecode VM

- [ ] **Compact bytecode** — stack/register hybrid VM, small instruction set, serialized byte array (no runtime memory image).
- [ ] **Portable** — identical semantics native and under `TARGET=web`; bytecode runs unchanged on both targets.
- [ ] **Deterministic execution** — same source → same bytecode → same behavior, for testing and web parity.
- [ ] **Sandbox limits** — call-depth cap, stack bounds, per-step op budget.
- [ ] **Disassembler** — `robi disasm` dumps a human-readable listing of a compiled module.

### Host↔script ABI

The contract between the Odin engine (host) and a compiled robiscript module.

- [ ] **Entrypoints** — `init(state)`, `update(state, dt)`, `draw(state)`, `on_event(state, event)`; `state` is passed in/out by the host.
- [ ] **Import table** — a fixed, allow-listed set of public engine procs callable from script. Nothing else is reachable.
- [ ] **Engine is source of truth** — all authoritative game state lives in Odin (`Game_State`, scenes, pools). Scripts are side-effect transforms over that state.
- [ ] **ASCII diagram** — module/entrypoint/import flow documented inline (see below).

```
┌─────────────── Odin host (engine) ───────────────┐
│  Game_State ──▶ state in/out ──▶ VM entrypoints  │
│      ▲                          (init/update/draw) │
│      │ alloc                    ┌───────────────┐ │
│  frame/scene/game arenas ◀── allocator ── robiscript VM
│      │                          └───────────────┘ │
│      │  proc imports (allowlist = public engine)  │
│      └────────────────◀───────────────────────────┘
└────────────────────────────────────────────────────┘
```

### Hot-reload contract

- [ ] **Trigger** — file watcher on `.robiscript` files → recompile module.
- [ ] **Swap** — replace the running bytecode module; no VM memory serialization involved.
- [ ] **State preservation** — engine state survives a reload unchanged; VM-internal variables (globals, module data) are re-initialized.
- [ ] **Re-derivability rule** — any value a script caches in the VM must be re-derivable from engine state on the next entry; scripts must not require their own caches to be correct.
- [ ] **Full reset** — explicit "reload game" action clears engine state too and cold-starts the module.

### Sandboxing / safety

- [ ] **No raw pointers** — no address escape; the VM cannot reach arbitrary host memory.
- [ ] **Bounds-checked** — all array/arena operations validated; out-of-range access is a hard, reported error.
- [ ] **Budgeted** — per-frame instruction budget so a runaway loop can't hang the editor or the web build.
- [ ] **LLM-generated code safety** — the same limits make AI-written scripts safe to run in-editor.

### Text editor

- [ ] **Tabbed editing** — multiple open files, unsaved-changes tracking, save/save-all.
- [ ] **Syntax highlighting** — robiscript lexer; no ODIN grammar required.
- [ ] **Find / replace** — in-file and across-project search.
- [ ] **Inline diagnostics** — parser/bytecode errors surface as editor rules / markers, wired into the harness loop.

### Filesystem tree

- [ ] **Project browser** — tree of `game/`, `engine/`, `editor/` and any robiscript roots.
- [ ] **Open / rename / delete / create** — creates and edits wired to the editor.
- [ ] **Root discovery** — no project file needed; root is detected from `Makefile` + `engine/` + `game/` at the repo root.

### Live game view

- [ ] **Embedded viewport** — the running game rendered inside an editor panel via the engine.
- [ ] **Transport** — play / pause / step / restart session.
- [ ] **Web parity** — same module output visible for `TARGET=web` via export (see Low priority).

### Console / log panel

- [ ] **Game log** — `debug_print()` output, engine logs, warnings/errors, with timestamps.
- [ ] **Structured levels** — info / warning / error severity filter, source location per entry.
- [ ] **Click-to-jump** — console lines jump to the matching source line in the editor.
- [ ] **Harness window** — the harness reads game log output to "see" failures, completing the error loop.

### World inspector / click-to-inspect

- [ ] **Object picking** — click a game object in the Live game view to select it.
- [ ] **Property panel** — selected object's position, sprite, and box state shown read-only (or editable where bound to script).
- [ ] **Script state view** — the selected object's robiscript values visible.
- [ ] **Scene/hierarchy list** — a flat list of active game objects to select from when clicking is awkward.

### Editor placement

- [ ] **`editor/` folder** — root-level, sibling of `engine/`, built with the engine itself.
- [ ] **Make targets** — `make editor` builds the app; `make editor TARGET=web` for a browser-hosted editor.

---

## Medium priority

### LLM harness

- [ ] **Odin implementation** — built with the engine, no external harness dependency.
- [ ] **Design inspiration** — pattern/approach inspired by a harness, but robi2d-specific and tightly integrated (only used for this project).
- [ ] **Chat / instruction panel** — natural-language drive of edits.
- [ ] **Selection → prompt** — selected editor text becomes in-domain context.
- [ ] **Apply-diff** — LLM patches applied into the editor via unified diff or whole-file replace.
- [ ] **Symbol map** — harness consumes the engine symbol map (from `llm_improvements.md` doc-comment work) to ground the model.
- [ ] **Error loop** — run game or `make check` → surface errors back → LLM fixes → re-run (red → fix → green). Tight, in-editor loop.

### Debugger / VM inspector

- [ ] **Step-through** — step over/into bytecode instructions.
- [ ] **Breakpoints** — set on source lines in the editor.
- [ ] **Stack / bindings inspector** — view VM call stack and variable values at the stop point.
- [ ] **Pairs with hot reload** — a mid-game stop + script swap is a natural debugging flow.

### Testing & verification

- [ ] **Golden bytecode tests** — compile `.robiscript` → bytecode snapshot, diff on change.
- [ ] **VM fuzzing** — random opcode streams must never crash or leak outside arenas.
- [ ] **Acceptance game** — a sample game written entirely in robiscript as the CI verification of the whole pipeline.
- [ ] **Test conventions** — follow existing `tests/*/` layout and `make test`.

### Git integration

- [ ] **Status / diff** — repo status and file diff panel.
- [ ] **Stage / commit** — from within the editor.
- [ ] **Branch** — create / switch / merge views.

### Terminal

- [ ] **Embedded PTY panel** — shell in the editor for `make`-style workflows.
- [ ] **Shared with harness** — the harness can issue commands (build / test) through this channel.

### LSP integration

- [ ] **Language server for robiscript** — go-to-definition, hover, auto-complete.
- [ ] **Diagnostics on open** — hoverable compile errors.
- [ ] **Wired into editor** — same rules/markers channel as inline diagnostics.

### Asset preview

- [ ] **Preview thumbnails** — textures, sprites and sprite-sheet entry previews inline in the filesystem tree.
- [ ] **Asset playback** — audio preview for sounds/streams.
- [ ] **Drag into game** — drag assets from the tree into the Live game view / script via the import surface.

### Per-frame performance panel

- [ ] **Frame stats** — FPS, frame time, draw-call/capacity usage where the engine exposes it.
- [ ] **robiscript cost** — ops + proc calls per frame, per module (cheap: the VM is deterministic).
- [ ] **Overlay** — HUD toggle on the Live game view, plus a graph panel.

### Screenshot & capture

- [ ] **Screenshot** — single-frame capture to disk for docs / sharing.
- [ ] **Recording** — brief gameplay capture (GIF/sequence) to attach to bug reports and to feed the harness ("freezes here").

### API reference panel

- [ ] **Symbol browser** — browse the engine symbol map (output of `llm_improvements.md` doc-comment work) from within the editor, not just via the harness.
- [ ] **Search** — look up a proc and its signature/hover docs while editing.

### Deterministic record / replay

- [ ] **Input recording** — record the input sequence for a session (the VM is deterministic, so replay is exact).
- [ ] **State snapshots** — engine state snapshot at replay start for reliable repro of a reported crash; pairs with the debugger.

### Asset watcher coverage

- [ ] **Hot-reload assets too** — file watcher extends beyond `.robiscript` (textures, audio, shaders on-disk) so asset edit re-fuels the loop; engine-side reload lives in `engine_improvements.md`.

### Editor config (optional, gitignored)

- [ ] **`.robieditor.json`** — window layout / open tabs, recent files, selected `GAME` and `TARGET` defaults (maps to the Makefile variable), robiscript root path.
- [ ] **No project file needed** — the repo itself is the project; this stays a lightweight session record only.

---

## Low priority

### Project templates

- [ ] **robiscript template** — sample game skeleton with module entrypoints and a scene loop, `make new`-style adoption.

### Web share / export

- [ ] **One-click export** — build the running game to WASM (`TARGET=web`) and serve it in a browser for playtesting; a companion to the Live game view.

### `robi` CLI

- [ ] **`robi run` / `robi build` / `robi check` / `robi disasm`** — a non-editor path paralleling the Makefile targets; also backends for the terminal and the harness.

### Editor polish

- [ ] Theming / DPI scaling, keymap driven from the separate input-model doc, window layout persistence through the `.robieditor.json`.