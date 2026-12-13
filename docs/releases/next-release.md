# Robi2D next release

This release moves the vendored karl2d to `beta-2026-12`, the pinned Odin
toolchain to `dev-2026-12`, and game drawing to one screen space in logical
pixels.

## What is in this release

- The engine, the runtime, and the optional SDL3 desktop wrapper
- The 14-scene examples app and the starter game template
- The asset tools: `assetc`, `trackc`, and `check_trace`
- Linux, macOS, and Windows desktop builds, the Android target, and the web
  build
- Headless runs, scripted scenarios, and trace checks
- A Windows native target with a CI job
- An Android target with a CI job

## Changes from beta-2026-11

- karl2d `beta-2026-12`, including Android support and the new shader compiler.
- Odin `dev-2026-12`.
- Screenshots and GIF frames read the screen through karl2d's
  `load_image_from_screen`.
- Shader loads report the compiler, linker, or backend message through
  `shader_get_last_error`.
- Circle outlines keep the old center placement with the new outline API.
- Rectangle outlines gain placement, origin, rotation, and a position and size
  form. The two new rectangle middle points are available.
- `engine/image.odin` wraps the karl2d RAM image API. Screenshots write PNG
  through `image_save_to_file`, and the screenshot path no longer imports
  `vendor:stb/image`.
- `engine/shader.odin` exposes compiled shaders, include resolution, matrix and
  array constants, and precompiled `.k2shader` loading.
- The audio test decodes a short OGG stream with the nil platform and nil
  audio backend.
- The UI text box initializes its edit state with the UI allocator.
- Window drawing uses logical pixels for raw shapes, textures, sprites, text,
  the camera, the mouse, touch, and the UI.
- karl2d gains a target content scale. The window follows the OS scale, and a
  render texture keeps its own pixel space by default.
- `render_texture_set_scaled` binds a screen-sized target at the window scale,
  so the scene camera still draws in logical pixels.
- Post-process textures and pass destinations use the content size. The final
  blit uses the logical screen size.
- `screen_set_scissor_rect` takes logical rects and converts them to physical
  pixels for the GPU.
- Event positions and screen sizes from `event_get_events` are logical pixels.
- `mouse_get_delta` is logical pixels.
- Dynamic text renders glyphs at the physical size, so it stays crisp on a
  high-DPI window.

## Breaking changes

- `Camera.camera_scale` is removed. The camera uses its zoom only.
- `mouse_position_to_logical` is removed. Use `mouse_get_position` or divide a
  physical value by `window_get_scale`.
- `mouse_get_delta` now returns logical pixels.
- `camera_world_to_screen` returns logical pixels on the window, and
  `camera_screen_to_world` accepts logical pixels on the window.
- Raw screen draws use logical pixels. Remove any extra `window_get_scale`
  multiplication.
- `render_texture_set` binds a render texture at content scale 1. Use
  `render_texture_set_scaled(texture, window_get_scale())` for a target that
  mirrors the window.
- Mouse move, mouse teleport, touch, screen resize, and window scale events now
  carry logical positions and sizes.

Physical pixels remain for framebuffer readback, screenshots, GIF capture,
render texture allocation, and the GPU scissor rect.

## Known limits

- Beta. The API may change.
- CI covers Linux, macOS, Windows, and Android x86_64. A physical arm64 Android
  device check stays manual.
- Games pin the engine by commit. The tag is a release label.
- Precompiled `.k2shader` files must be rebuilt with `make shaders` after a
  karl2d tag change.
- The audio decode test needs no sound device. Playback on a real device stays
  in the backlog as a manual check.
- A static font still draws its pre-baked glyphs, so it can look soft on a
  high-DPI window. Dynamic fonts size their glyphs for the active scale.

## License

Robi2D is licensed under the zlib license. See `LICENSE`. Bundled third-party
work keeps its own terms; see `licenses/` and `vendor/karl2d/LICENSE`.

Read `README.md` to install and run. Read `docs/start_here.md` for the engine
concepts.
