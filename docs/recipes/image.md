# Image recipe

`engine/image.odin` wraps the karl2d RAM image API. An `Image` is CPU memory, not
a GPU texture. Use it to build or edit pixels, then save the result or read it
back. Drawing goes through `texture`, `sprite`, or `ui_image`.

## Load and save

```odin
image, err := engine.image_load_from_file("assets/icon.png")
if !engine.asset_error_ok(err) {
	message_buf: [256]u8
	engine.logger_errorf(
		"icon: %s",
		engine.asset_error_format(err, message_buf[:]),
	)
	return
}
defer engine.image_destroy(image)

engine.image_set_pixel(image, 0, 0, engine.COLOR_RED)
engine.image_fill_rect(image, engine.Rect{2, 2, 8, 8}, engine.COLOR_BLUE)
if !engine.image_save_to_file(image, "shots/icon.png", .PNG) {
	engine.logger_error("icon: save failed")
}
```

`image_load_from_file`, `image_load_from_bytes`, `image_load_from_screen`, and
`image_load_from_render_texture` all return an image the caller frees with
`image_destroy`. `image_save_to_bytes` returns bytes the caller frees with
`delete(bytes, allocator)`.

## Create and edit

```odin
image := engine.image_create(64, 64)
defer engine.image_destroy(image)

engine.image_fill(image, engine.COLOR_BLANK)
engine.image_blit(image, {0, 0}, source)
engine.image_blit_rect(image, {16, 0}, source, engine.Rect{0, 0, 16, 16})
engine.image_blit_fit(image, engine.Rect{0, 0, 64, 64}, source, engine.image_get_rect(source))
```

`image_blit` and `image_blit_rect` copy without scaling. `image_blit_fit`
scales with point filtering. Every call clips to the destination bounds.

## Screen readback

`image_load_from_screen` copies the current backbuffer. Call it after drawing
and before `screen_present`.

```odin
image, err := engine.image_load_from_screen()
if !engine.asset_error_ok(err) {
	engine.logger_error("screen read failed")
	return
}
defer engine.image_destroy(image)
```

The nil render backend has no pixels, so it returns `.Create_Failed`.
`screen_read_backbuffer` and the screenshot writer build on this call.

## Formats

`Image_File_Format` selects the encoder: `.PNG`, `.QOI`, `.TGA`, `.BMP`, or
`.JPEG`. The format decides the file contents; the filename extension does not.
