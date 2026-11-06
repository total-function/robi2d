# Asset errors and cache

Two rules keep asset loading predictable. Every load reports why it failed, and
the optional cache owns a resource until the last caller releases it.

## Load errors

Loaders return `(value, err: Asset_Error)`. On failure the value is the zero
value: `{}` for a texture, `TEXTURE_NONE` for a handle, `nil` for a stream.

| Kind | Meaning |
|---|---|
| `None` | The load succeeded |
| `File_Not_Found` | The path does not exist |
| `File_Unreadable` | The file exists but cannot be read |
| `Out_Of_Memory` | The read ran out of memory |
| `Invalid_Data` | The bytes are not a valid file for this loader |
| `Create_Failed` | The render or audio backend rejected the resource |
| `Option_Mismatch` | The cache holds this path with other load options |

`err.path` names the file that failed and is empty for create failures. It
points at the string the load call received, so copy it if the error must
outlive that call.

Whole-file loaders read the file first and then hand the bytes to the decoder.
That gives exact read errors. A decode that runs out of memory reports
`Invalid_Data`, because karl2d does not report its cause.

```odin
texture, err := texture_load_from_file("player.png")
if !asset_error_ok(err) {
	message_buf: [256]u8
	logger_errorf("player sprite: %s", asset_error_format(err, message_buf[:]))
}
```

`audio_stream_load_from_file` is the exception. It streams from disk while it
plays, so it opens the file to check for a missing path and lets the decoder
report bad data.

## Cache

`Asset_Cache` is optional. A game that loads each asset once can call the plain
loaders and skip it.

```odin
cache: Asset_Cache
asset_cache_init(&cache, allocator)

texture, err := asset_cache_load_texture(&cache, "player.png")
// ...
asset_cache_release(&cache, "player.png", .Texture)
asset_cache_destroy(&cache)
```

The cache keys entries by path and kind: `Texture`, `Shader`, `Audio_Clip`, and
`Audio_Sound`. Two loads of the same path increment a reference count and return
the same handle. The last release frees the resource.

The cache stores a hash of the load options with each entry. A texture loaded
with `Texture_Load_Options` and the same path loaded without them does not share
the entry: the second load returns `Option_Mismatch`. Shaders compare their
`layout_formats` the same way. One cache, one option set per path.

- A failed load is not cached, so the next call tries again.
- Audio streams are not cached, because a stream owns one playback position.
- A shader is keyed by both files. Release it with
  `asset_cache_release_shader(cache, vertex_path, fragment_path)`.
- `asset_cache_release` refuses `.Shader`, so the two paths cannot drift apart.
- A release for an uncached path logs a warning and returns false.
- `asset_cache_destroy` frees whatever is still cached. Call it only after every
  load is released.
- Do not pass a cached handle to `texture_destroy`, `shader_destroy`,
  `audio_clip_destroy`, `audio_sound_destroy`, or a texture atlas. Release it
  through the cache.
- Do not mix a plain load and a cached load of the same path. Each owns its own
  resource.

The cache is not thread safe. The engine loads on one thread.

## Texture atlas packing

`atlas_pack` turns a list of region sizes into atlas positions. It is a pure
function with no GPU calls, so it runs headless.

```odin
entries := []Atlas_Pack_Entry{{16, 16}, {32, 16}}
result, ok := atlas_pack(entries, 256, 2)
if !ok {
	// An entry is zero or wider than max_width.
}
// result.placements[i] belongs to entries[i].
atlas_pack_destroy(&result)
```

The packer sorts entries by height and fills each row in turn. A row is no wider
than `max_width`, and `padding` is the gap between placements. An empty input
returns `ok = true` with no placements. The caller owns `result` and calls
`atlas_pack_destroy` when done.

## Audio ownership

`audio_sound_load_from_file`, `audio_sound_load_from_bytes`, and
`audio_sound_load_from_bytes_raw` load a clip and create a sound that owns the
clip. `audio_sound_destroy` frees the sound and then the clip. A cached sound
follows the same rule, so the last release frees both.

`audio_sound_create_from_audio_clip` is different. The caller owns the clip, so
destroying that sound frees only the sound.

`Audio_Sound` and `Audio_Stream` are structs, not karl2d aliases. They store
volume, pan, pitch, loop, and bus, because karl2d has no getters for those
values. Setters take a pointer and update the stored value after calling karl2d.

The `bus` field is a routing target, not the owner of the bus. Read the volume
from the `Audio_Bus` the game owns, not from a copy inside a sound or stream.

## Test limits

Loader tests run without a window or GPU. They cover a missing file and invalid
audio data. Invalid image data, shaders, and render textures cannot be tested
headless, because karl2d decodes through a frame allocator that only
`karl2d.init` sets.
