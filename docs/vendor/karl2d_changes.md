# Karl2D Vendored Sources

`vendor/karl2d/` holds the sources of the karl2d `beta-2026-12` tag. `tools/sync_vendor.sh`
downloads the tag archive and extracts it, so `vendor/` never gets a nested `.git`
directory. To move to another tag, run:

```
KARL2D_TAG=beta-2026-12 ./tools/sync_vendor.sh
```

The tag moves the pinned Odin toolchain to `dev-2026-12`. The older compiler
cannot build the new Image and JPEG code.

## Trimmed directories

The sync removes `examples/`, `tests/`, `tools/`, and `.github/` from the
extracted tag. The engine does not build against them. The examples also carry
third-party art and audio with separate terms, so the repository and the engine
archives do not ship them. Keep this list in sync with `tools/sync_vendor.sh`.

The sync keeps `build_android/`, `build_web/`, `default_fonts/`,
`default_shaders/`, `font_cache/`, `log/`, `opentype/`,
`platform_bindings/`, and `vorbis/`. The Roboto notice for the default font is in
`licenses/roboto-license`.

## Local changes

Eight local changes are needed on top of `beta-2026-12`. Three are submitted
upstream: #341 adds the nil platform, #344 removes the Wayland trailing commas,
and #345 adds the shader error getter. #344 and #345 are drafts. The patches
stay in `tools/patches/` until a karl2d tag includes them.

- `platform_mac.odin` forwards only Command-modified key events to AppKit, and
  it skips Cmd+A, Cmd+C, Cmd+V, and Cmd+X. The UI handles those shortcuts.
  Forwarding them made AppKit beep because it has no matching menu item.
  Forwarding Control as well made Ctrl+C and Ctrl+V beep, so Control stays in
  karl2d too.
- `platform_linux_window_wayland.odin:634-635` has a trailing comma before `)`
  in the `xdg_toplevel_listener` callbacks. The gate's `-vet-style` rejects this
  form as a syntax error, so the gate fails on Linux. A plain `odin check`
  accepts it. Remove the two commas. The patch stays with `dev-2026-12`. Verify
  it with `make check`.
- `platform_nil.odin` adds a nil platform, selected with
  `-define:KARL2D_PLATFORM=nil`. It reports the requested screen size, a default
  scale of `1`, and no events. Every window operation is a no-op. The
  integration fake sets the scale, so a test can run at 200%. Pair it with
  `KARL2D_RENDER_BACKEND=nil` and `KARL2D_AUDIO_BACKEND=nil` for a run without
  a window, GPU, or audio device. `karl2d.odin` selects it before the OS
  platform. `make headless` uses this combination and stops after
  `HEADLESS_FRAMES` frames.
- `karl2d.odin`, `render_backend_interface.odin`, `render_backend_gl.odin`,
  `render_backend_webgl.odin`, and `render_backend_d3d11.odin` keep the last
  shader compile or load error. `compile_shader_from_bytes`,
  `compile_shader_from_files`, and `load_shader` clear the message at the start
  and store the new text on failure. The message lives in
  `Render_Backend_State.last_shader_error_buffer` (4096 bytes, truncated when
  longer), so it survives after the backend reuses its own log buffer. GL and
  WebGL copy their compile and link logs. D3D11 stores the HRESULT from
  `CreateVertexShader`, `CreateInputLayout`, `CreatePixelShader`, and the
  constant buffer. `get_last_shader_error` returns the text. The engine wraps it
  in `shader_get_last_error`.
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
- `platform_android.odin` and `karl2d.odin` add Android back button emulation.
  By default Back keeps Android's behavior: the activity finishes and karl2d
  reports a close event. `set_android_back_button_emulates_escape(true)` makes
  Back send Escape key events instead. The engine exposes this as
  `back_button_set_mode`, with `.Quit` as the default and `.Escape` as the
  opt-in.
- `karl2d.odin` adds `set_content_scale`, `get_content_scale`, and
  `get_projection_matrix`. The projection divides the target size by the
  content scale, so drawing uses content units. `0` means auto: the window uses
  the OS scale and a render texture uses `1`. A window scale change rebuilds
  the projection. Dynamic text includes the content scale in
  `_font_render_size`, so glyphs stay crisp and `inv_render_scale` still cancels
  the scale. `screen_to_camera` and `camera_to_screen` use the content height
  for `flip_y`. The projection getter lets the integration test check the
  divide. `platform_nil.odin` gains a `window_scale` field for the test fake.
  The engine wraps the setter in `render_texture_set` and
  `render_texture_set_scaled`.

Each change is stored in `tools/patches/` and applied by `tools/sync_vendor.sh`
after it extracts the tag. The script applies the patches in filename order and
fails when one does not apply, so a vendor sync keeps every patch.

## Screen readback

`beta-2026-12` adds `read_backbuffer`, `read_render_texture`, and
`load_image_from_screen`. The engine takes screenshots and GIF frames through
`load_image_from_screen`, which copies the rows top-down. The old local
`read_backbuffer_pixels` patch is gone.

## Shader artifacts

The shader compiler writes `.k2shader` files. The format carries a compiler
version, so a karl2d tag change needs a rebuild with `make shaders`. The engine
still compiles its default and post-process shaders from source at run time.

## Fixed upstream

The patches below were needed for older tags and are fixed upstream, so do not
re-apply them.

- `beta-2026-12`: the shader compiler reports `Compile_Error`, and the D3D11
  backend receives DXBC bytecode instead of compiling HLSL itself.
- `beta-2026-11`: `shutdown` calls `_destroy_font(FONT_DEFAULT)` directly, so
  the default font shutdown leak patch (`0003-font-shutdown-leak.patch`) is gone.
- `beta-4`: `set_screen_size` sizes the swapchain from the physical screen size
  (`pf.get_screen_width(s.pf_state)`), so the HiDPI patch is gone.
- `beta-4`: X11 `x11_get_window_scale` returns `s.window_scale` instead of a
  hardcoded `1`.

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
