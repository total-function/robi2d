package engine

// Sprite is one texture region. source is the pixel rectangle inside texture.
// A negative source width or height flips the sprite.
Sprite :: struct {
	// texture holds the image that source refers to.
	texture: Texture,
	// source is the pixel rectangle drawn from texture.
	source:  Rect,
}

// Sprite_Draw_Rect is the destination and pivot for one sprite draw.
// texture_draw_fit subtracts origin from destination, so the top-left corner of
// the drawn sprite is destination - origin. The default pivot is the center.
Sprite_Draw_Rect :: struct {
	// destination is the rect passed to texture_draw_fit.
	destination: Rect,
	// origin is the pivot offset inside destination, in pixels.
	origin:      Vec2,
}

// sprite_draw_rect returns the destination and pivot for a sprite drawn at
// position. The sprite is centered on position, so origin is half the scaled
// size. scale multiplies the source size and uses its magnitude, so a negative
// scale does not flip the sprite.
sprite_draw_rect :: proc(sprite: Sprite, position: Vec2, scale: f32) -> Sprite_Draw_Rect {
	width := abs(sprite.source.w) * abs(scale)
	height := abs(sprite.source.h) * abs(scale)
	return {
		destination = {position.x, position.y, width, height},
		origin = {width / 2, height / 2},
	}
}

// sprite_draw draws the sprite centered on position. scale multiplies the
// source size, rotation is in radians around the center, and tint multiplies
// the texture colors. COLOR_WHITE leaves the colors unchanged. A zero texture
// draws nothing.
sprite_draw :: proc(
	sprite: Sprite,
	position: Vec2,
	scale: f32 = 1,
	rotation: f32 = 0,
	tint: Color = COLOR_WHITE,
) {
	rect := sprite_draw_rect(sprite, position, scale)
	texture_draw_fit(sprite.texture, sprite.source, rect.destination, rect.origin, rotation, tint)
}
