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
- `P` or `Escape` pauses. `F3` shows the debug overlay.

## What it measures

Once per second the scene prints:

```text
bunnymark: sprites=20000 frame=24.70ms queued_draw_calls=1 queued_vertices=20004 drawn_vertices=120000
```

- `drawn_vertices` is `sprites * 6`, the vertices the sprite draw submits.
- `queued_draw_calls` and `queued_vertices` come from `draw_get_state`. They
  describe the batch that has not flushed yet, not the whole frame. See the
  wall below.
- The scene has its own `bunnymark/music.ogg` loop.

The sprite is `assets/examples/bunnymark/bunny.png`. When the pack is missing
or there is no GPU, the scene builds the same 16x16 image in code, and a
headless run still draws rectangles in its fallback path.

## Results

Measured on the dev machine at 1280x720 logical size, with a 60 fps cap:

| Sprites | Frame time | Drawn vertices | Queued batch |
|---|---|---|---|
| 1,000 | 16.9 to 17.2 ms | 6,000 | 1 call, 6,000 vertices |
| 5,000 | 16.4 to 16.6 ms | 30,000 | 1 call, 30,000 vertices |
| 10,000 | 16.7 to 16.8 ms | 60,000 | 1 call, 10,002 vertices |
| 20,000 | 24.1 to 25.4 ms | 120,000 | 1 call, 20,004 vertices |

Hardware varies. Do not use these numbers as a gate. The 20,000 case is the
first to fall below 60 fps on this machine. At 10,000 the frame still fits the
16.7 ms cap, and the queued count shows that the earlier vertices already
flushed.

## Test

`bunnymark_spawns_and_culls`:

- spawns 1000 sprites;
- updates one frame and checks every position is finite;
- trims to 400, then 100, then 0;
- grows to the 20,000 cap and checks the cap holds.

## Wall

`draw_get_state` reports the queued batch, and a flush resets the counters.
A frame that draws more than one batch cannot report its total draw calls or
total vertices from the public API. The scene reports the exact submitted
vertex count from the sprite count and labels the engine values as queued.
A cumulative per-frame counter belongs in a later engine change; see the
backlog.
