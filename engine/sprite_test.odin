#+build !js
package engine

import "core:testing"

@(test)
sprite_draw_rect_centers_the_scaled_source_on_the_position :: proc(t: ^testing.T) {
	// Given a 16x8 sprite
	sprite := Sprite {
		source = {0, 0, 16, 8},
	}

	// When it is placed at 100,50 with scale 2
	rect := sprite_draw_rect(sprite, {100, 50}, 2)

	// Then the destination has the scaled size and the pivot is its center
	testing.expect_value(t, rect.destination, Rect{100, 50, 32, 16})
	testing.expect_value(t, rect.origin, Vec2{16, 8})
}

@(test)
sprite_draw_rect_uses_the_scale_magnitude :: proc(t: ^testing.T) {
	// Given a 10x4 sprite
	sprite := Sprite {
		source = {4, 8, 10, 4},
	}

	// When it is drawn at half scale
	rect := sprite_draw_rect(sprite, {10, 20}, 0.5)

	// Then the size is halved and the negative-scale rule does not flip it
	testing.expect_value(t, rect.destination, Rect{10, 20, 5, 2})
	testing.expect_value(t, rect.origin, Vec2{2.5, 1})
}

@(test)
sprite_draw_rect_treats_a_flipped_source_as_a_positive_size :: proc(t: ^testing.T) {
	// Given a sprite with a negative source width
	sprite := Sprite {
		source = {16, 0, -16, 8},
	}

	// When it is drawn at scale 1
	rect := sprite_draw_rect(sprite, {0, 0}, 1)

	// Then the destination size is positive and the pivot is still centered
	testing.expect_value(t, rect.destination, Rect{0, 0, 16, 8})
	testing.expect_value(t, rect.origin, Vec2{8, 4})
}
