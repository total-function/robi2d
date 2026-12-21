# Bunnymark

A sprite throughput benchmark. It is not one of the seven games.

## Run

```sh
make run GAME=examples
```

Press `Bunnymark`, then a count button. To start at a count from the shell:

```sh
./bin/examples --example Bunnymark --sprites 20000
```

## Controls

- `1k`, `5k`, `10k`, `20k` set the live sprite count.
- `+1k` adds 1000, `-1k` removes 1000, `Clear` removes every sprite.
- Gamepad `A` adds 1000, `B` removes 1000, `X` clears, and `Y` cycles `1k`, `5k`, `10k`, and `20k`.
- `P` or `Escape` pauses. `F3` shows the debug overlay.

## What it measures

Once per second the scene prints:

```text
bunnymark: sprites=20000 frame=24.70ms frame_draw_calls=21 frame_vertices=121494 queued_draw_calls=1 queued_vertices=20004 drawn_vertices=120000
```

- `frame_draw_calls` and `frame_vertices` come from `draw_get_frame_state`.
  They are the complete totals for the previous frame. They include every
  flushed batch plus the sprite draws, the HUD, the shell, and the UI.
- `queued_draw_calls` and `queued_vertices` come from `draw_get_state`. They
  count only the batch that has not flushed at the print point. A flush resets
  them.
- `drawn_vertices` is `sprites * 6`. It counts sprite vertices only, so you can
  see the sprite share apart from the HUD and UI.

The scene reads the frame totals in `scene_update`. The counters still hold the
previous frame there. `screen_clear` resets them later in the step, so a read
after that point would report a partial frame.

The scene has its own `audio/music/bunnymark.ogg` loop.

The sprite is `assets/examples/pack/sprites/bunny.png`. When the pack is missing
or there is no GPU, the scene builds the same 16x16 image in code, and a
headless run still draws rectangles in its fallback path.

## Results

Measured on the dev machine at 1280x720 logical size, with a 60 fps cap:

| Sprites | Frame time | Frame totals | Queued batch |
|---|---|---|---|
| 1,000 | 16.9 to 17.2 ms | 17 to 19 calls, 7,278 to 7,488 vertices | 1 call, 6,000 vertices |
| 5,000 | 16.4 to 16.6 ms | 19 calls, 31,488 vertices | 1 call, 30,000 vertices |
| 10,000 | 16.7 to 16.8 ms | 20 calls, 61,494 vertices | 1 call, 10,002 vertices |
| 20,000 | 24.1 to 25.4 ms | 21 calls, 121,494 vertices | 1 call, 20,004 vertices |

Frame time comes from a visible run. Frame totals come from a headless run
with a fixed step, because the count is the same on every backend. Hardware
varies, so do not use these numbers as a gate. The 20,000 case is the first to
fall below 60 fps on this machine. At 10,000 the frame still fits the 16.7 ms
cap, and the queued count shows that the earlier vertices already flushed.

## Test

`bunnymark_spawns_and_culls`:

- spawns 1000 sprites;
- updates one frame and checks every position is finite;
- trims to 400, then 100, then 0;
- grows to the 20,000 cap and checks the cap holds.
