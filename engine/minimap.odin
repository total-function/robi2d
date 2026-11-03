package engine

import "base:runtime"
import "core:mem"

// Minimap holds one texture pixel per tile. It has no GPU state of its own
// beyond the texture, so `minimap_build` is a pure fill that tests can run
// without a device.
Minimap :: struct {
	texture:   Texture,
	pixels:    []Color,
	width:     int,
	height:    int,
	origin:    Tile_Position,
	allocator: runtime.Allocator,
}

// Minimap_Layer paints one world map layer. `color_for` returns a transparent
// color to leave the pixel from a lower layer unchanged.
Minimap_Layer :: struct($Tile: typeid) {
	layer:     int,
	color_for: proc(tile: Tile) -> Color,
}

// Minimap_Options describes the map window to fill.
Minimap_Options :: struct($Tile: typeid) {
	// origin is the world tile drawn at pixel 0, 0.
	origin: Tile_Position,
	// fog fills a pixel whose chunk is not loaded. Use it to show streaming.
	fog:    Color,
	// layers paint in order. The first layer is the base; later layers paint
	// over it when their color has alpha above zero.
	layers: []Minimap_Layer(Tile),
}

// minimap_init allocates the pixel buffer and the texture. The caller owns both
// and frees them with minimap_destroy.
@(require_results)
minimap_init :: proc(
	width: int,
	height: int,
	allocator := context.allocator,
) -> (
	minimap: Minimap,
	err: Asset_Error,
) {
	if width <= 0 || height <= 0 {
		return {}, Asset_Error{kind = .Create_Failed}
	}

	pixels := make([]Color, width * height, allocator)
	texture, texture_err := texture_create(width, height, .RGBA_8_Norm)
	if !asset_error_ok(texture_err) {
		delete(pixels, allocator)
		return {}, texture_err
	}
	texture_set_filter(texture, .Point)
	return Minimap {
		texture = texture,
		pixels = pixels,
		width = width,
		height = height,
		allocator = allocator,
	}, {}
}

// minimap_destroy frees the texture and the pixel buffer. A zero Minimap is safe.
minimap_destroy :: proc(minimap: ^Minimap) {
	if minimap.texture.handle != TEXTURE_NONE {
		texture_destroy(minimap.texture)
	}
	delete(minimap.pixels, minimap.allocator)
	minimap^ = {}
}

// minimap_clear fills every pixel with one color.
minimap_clear :: proc(minimap: ^Minimap, color: Color) {
	for &pixel in minimap.pixels {
		pixel = color
	}
}

// minimap_set_pixel writes one pixel and returns false when it is outside the
// minimap.
minimap_set_pixel :: proc(minimap: ^Minimap, x, y: int, color: Color) -> bool {
	if x < 0 || x >= minimap.width || y < 0 || y >= minimap.height {
		return false
	}
	minimap.pixels[y * minimap.width + x] = color
	return true
}

// minimap_build fills the pixels from the loaded chunks of a world map. It
// returns how many pixels were loaded. A pixel whose chunk is not loaded gets
// `options.fog`.
minimap_build :: proc(
	minimap: ^Minimap,
	world_map: ^World_Map($Tile),
	options: Minimap_Options(Tile),
) -> int {
	assert(len(options.layers) > 0, "minimap_build: options.layers must not be empty")
	minimap.origin = options.origin
	loaded := 0
	for y in 0 ..< minimap.height {
		for x in 0 ..< minimap.width {
			tile_position := Tile_Position{options.origin.x + x, options.origin.y + y}
			color := options.fog
			found_any := false
			for layer in options.layers {
				tile, found := world_map_get(world_map, tile_position, layer.layer)
				if !found {
					continue
				}
				found_any = true
				layer_color := layer.color_for(tile)
				if layer_color.a > 0 {
					color = layer_color
				}
			}
			if found_any {
				loaded += 1
			}
			minimap.pixels[y * minimap.width + x] = color
		}
	}
	return loaded
}

// minimap_upload sends the pixel buffer to the texture. Call it after
// minimap_build. It returns false when the backend rejects the update.
minimap_upload :: proc(minimap: ^Minimap) -> bool {
	if minimap.texture.handle == TEXTURE_NONE {
		return false
	}
	bytes := mem.slice_to_bytes(minimap.pixels)
	return texture_update(minimap.texture, bytes, {0, 0, f32(minimap.width), f32(minimap.height)})
}

// minimap_set_marker draws a square marker centered on a world tile. `radius`
// is the number of pixels on each side of the center. It returns false when the
// tile is outside the current window.
minimap_set_marker :: proc(
	minimap: ^Minimap,
	tile_position: Tile_Position,
	color: Color,
	radius: int = 0,
) -> bool {
	center, inside := minimap_tile_to_texture(minimap^, tile_position)
	if !inside {
		return false
	}
	side := clamp(radius, 0, max(minimap.width, minimap.height))
	for y in center.y - side ..= center.y + side {
		for x in center.x - side ..= center.x + side {
			minimap_set_pixel(minimap, x, y, color)
		}
	}
	return true
}

// minimap_texture returns the texture to pass to `ui_image` or `texture_draw`.
minimap_texture :: proc(minimap: Minimap) -> Texture {
	return minimap.texture
}

// minimap_tile_to_texture maps a world tile to a minimap pixel. `inside` is
// false when the tile is outside the current window.
minimap_tile_to_texture :: proc(
	minimap: Minimap,
	tile_position: Tile_Position,
) -> (
	pixel: [2]int,
	inside: bool,
) {
	pixel = {tile_position.x - minimap.origin.x, tile_position.y - minimap.origin.y}
	inside = pixel.x >= 0 && pixel.x < minimap.width && pixel.y >= 0 && pixel.y < minimap.height
	return
}
