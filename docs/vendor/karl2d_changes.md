# Karl2D Vendored Sources

`vendor/karl2d/` holds the sources of the karl2d `beta-4` tag. `tools/sync_vendor.sh`
downloads the tag archive and extracts it, so `vendor/` never gets a nested `.git`
directory. To move to another tag, run:

```
KARL2D_TAG=beta-5 ./tools/sync_vendor.sh
```

## Local changes

Eight local changes are needed on top of `beta-4`.

- `platform_mac.odin` forwards only Command-modified key events to AppKit, and
  it skips Cmd+A, Cmd+C, Cmd+V, and Cmd+X. The UI handles those shortcuts.
  Forwarding them made AppKit beep because it has no matching menu item.
  Forwarding Control as well made Ctrl+C and Ctrl+V beep, so Control stays in
  karl2d too.
- `platform_linux_window_wayland.odin:633-634` has a trailing comma before `)`
  in the `xdg_toplevel_listener` callbacks. `make check` runs `-vet-style` over
  the whole program, so the gate fails on Linux with a syntax error. Remove the
  two commas. This is the only change needed to make `make check` pass with the
  pinned toolchain.
- `karl2d.odin` shutdown destroys every font in `s.fonts`, including the
  default font. `destroy_font` refuses to destroy `FONT_DEFAULT`, and
  `delete(s.fonts)` frees only the dynamic array, not the `fc.Font` data in
  each `Font_Data`. Without the change, the default font's cloned TTF data
  (158,604 bytes) and its kerning map (1,408 bytes) leaked on every run.
  Shutdown calls a private helper for each font index before
  `fc.destroy_cache` and `delete(s.fonts)`. The public `destroy_font` keeps
  its guard, so game code still cannot destroy the default font.
  The automated gate cannot catch this leak: the unit and integration tests
  use the fake karl2d state and never create the real font cache. The debug
  build's tracking allocator is the detector, for example `make check-leaks`.
- `render_backend_interface.odin`, `render_backend_gl.odin`, and `karl2d.odin`
  add `read_backbuffer_pixels`. It flushes the current batch, reads the default
  framebuffer with `gl.ReadPixels`, and flips rows top-down. The nil, WebGL, and
  D3D11 backends return false. The engine uses it for `make screenshot`.
- `platform_null.odin` adds a null platform, selected with
  `-define:KARL2D_PLATFORM=null`. It reports the requested screen size, scale
  `1`, and no events. Every window operation is a no-op. Pair it with
  `KARL2D_RENDER_BACKEND=nil` and `KARL2D_AUDIO_BACKEND=nil` for a run without
  a window, GPU, or audio device. `karl2d.odin` selects it before the OS
  platform. `make headless` uses this combination and stops after
  `HEADLESS_FRAMES` frames.
- `render_backend_interface.odin`, `karl2d.odin`, `render_backend_gl.odin`,
  `render_backend_webgl.odin`, and `render_backend_d3d11.odin` keep the last
  shader compile or link error. Each backend copies the log into
  `Render_Backend_State.last_shader_error_buffer`, and `load_shader_from_bytes`
  clears it at the start of each load. `get_last_shader_error` returns the text.
  The engine wraps it in `shader_get_last_error`. D3D11 also reports a compile
  failure that produces no error blob, so a driver that cannot start has a
  message.
- `karl2d.odin` adds `get_batch_state`, a read-only view of the queued draw call
  and vertex counts. It adds no batch size control: `VERTEX_BUFFER_MAX` still
  sizes the CPU buffer and every backend GPU buffer. The engine wraps it in
  `draw_get_state`, and a flush resets both counts.
- `karl2d.odin` adds `get_frame_batch_state` and `reset_frame_batch_state`. A
  frame total must include batches that already flushed, not just the queued
  one. `draw_current_batch` adds each submitted batch to the frame totals, and
  `clear` resets them for the next frame. The engine wraps them in
  `draw_get_frame_state` and `draw_frame_reset`. `draw_get_state` still reports
  only the queued batch.

Each change is stored in `tools/patches/` and applied by `tools/sync_vendor.sh`
after it extracts the tag. The script fails when a patch does not apply, so a
vendor sync keeps every patch.

Both patches below were needed for the older `karl2d-jam-hotfix-1` sources.
`beta-4` fixes them upstream, so do not re-apply them.

- `set_screen_size` now sizes the swapchain from the physical screen size
  (`pf.get_screen_width(s.pf_state)`), so the HiDPI patch is gone.
- X11 `x11_get_window_scale` returns `s.window_scale` instead of a hardcoded `1`.

If a new local change becomes necessary, keep it small and record it here.

## What karl2d does not expose

- **Clipboard.** There is no clipboard API, so `ui_set_clipboard` takes
  callbacks. The SDL3 desktop wrapper supplies them through `engine_sdl3`. The
  UI also keeps an in-process copy, so text copy and paste work when the
  platform clipboard is missing or rejects a write. On Linux, `engine_sdl3`
  prefers SDL's X11 driver when `DISPLAY` is set, because the Wayland clipboard
  needs a focused SDL window. The web build stays on karl2d and has no native
  clipboard yet.
- **Gamepad hotplug.** karl2d polls a fixed gamepad list and does not report a
  gamepad that appears after startup. The SDL3 desktop wrapper replaces the
  gamepad queries through `Gamepad_Backend`, which adds hotplug and vibration.
  Keyboard, mouse, and text stay on karl2d.
- **Decode error causes.** `load_*_from_file` returns `(value, bool)` and logs
  the reason. The engine reports what it can check itself: a missing file, an
  unreadable file, out-of-memory at read time, and invalid data.
