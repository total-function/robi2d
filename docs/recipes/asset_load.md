# Asset load recipe

Goal: load an image and report a failure without panicking.

`texture_load_from_bytes` decodes and uploads the image. `#load` embeds the
file in the binary. Check the returned `Asset_Error` before you use the
texture.

```odin
path_texture, path_texture_err := engine.texture_load_from_bytes(
	#load("../../assets/game_test/pack/sprites/tileset_path.png"),
)
if !engine.asset_error_ok(path_texture_err) {
	message_buf: [256]u8
	engine.logger_errorf(
		"world scene: %s",
		engine.asset_error_format(path_texture_err, message_buf[:]),
	)
}
world_scene_data.path_texture = path_texture
```

For a file read at run time, call `texture_load_from_file`. For a shared cache
that loads once and releases by reference, use `asset_cache_init` and
`asset_cache_load_texture`.

Source: `game/game_test/world_scene.odin` (`world_scene_init`).
