#+build !js
package engine

import "core:testing"

@(test)
color_lerp_midpoint_blends_every_channel :: proc(t: ^testing.T) {
	// Given two colors with different alpha
	a := Color{0, 0, 0, 0}
	b := Color{100, 200, 50, 254}

	// When
	midpoint := color_lerp(a, b, 0.5)

	// Then
	testing.expect_value(t, midpoint, Color{50, 100, 25, 127})
}

@(test)
color_lerp_clamps_out_of_range_progress :: proc(t: ^testing.T) {
	// Given
	a := Color{10, 20, 30, 40}
	b := Color{100, 110, 120, 130}

	// When/Then
	testing.expect_value(t, color_lerp(a, b, -1), a)
	testing.expect_value(t, color_lerp(a, b, 2), b)
}

@(test)
color_darken_halves_rgb_and_keeps_alpha :: proc(t: ^testing.T) {
	// Given
	color := Color{100, 50, 200, 128}

	// When
	darkened := color_darken(color, 0.5)

	// Then
	testing.expect_value(t, darkened, Color{50, 25, 100, 128})
}

@(test)
color_darken_beyond_one_is_black_and_keeps_alpha :: proc(t: ^testing.T) {
	// Given
	color := Color{100, 50, 200, 128}

	// When
	darkened := color_darken(color, 2)

	// Then
	testing.expect_value(t, darkened, Color{0, 0, 0, 128})
}

@(test)
color_lighten_halves_the_distance_to_white :: proc(t: ^testing.T) {
	// Given
	color := Color{0, 100, 200, 128}

	// When
	lightened := color_lighten(color, 0.5)

	// Then
	testing.expect_value(t, lightened, Color{128, 178, 228, 128})
}

@(test)
color_lighten_white_stays_white :: proc(t: ^testing.T) {
	// Given
	color := COLOR_WHITE

	// When
	lightened := color_lighten(color, 0.5)

	// Then
	testing.expect_value(t, lightened, COLOR_WHITE)
}

@(test)
color_from_hex_reads_rgb_and_uses_the_alpha_argument :: proc(t: ^testing.T) {
	// Given
	hex := "#1a2b3c"

	// When
	color, ok := color_from_hex(hex, 200)

	// Then
	testing.expect_value(t, ok, true)
	testing.expect_value(t, color, Color{26, 43, 60, 200})
}

@(test)
color_from_hex_reads_eight_digits_with_embedded_alpha :: proc(t: ^testing.T) {
	// Given a hex string without a leading hash
	hex := "1a2b3c80"

	// When
	color, ok := color_from_hex(hex)

	// Then
	testing.expect_value(t, ok, true)
	testing.expect_value(t, color, Color{26, 43, 60, 128})
}

@(test)
color_from_hex_rejects_a_wrong_length :: proc(t: ^testing.T) {
	// Given
	hex := "12345"

	// When
	_, ok := color_from_hex(hex)

	// Then
	testing.expect_value(t, ok, false)
}

@(test)
color_from_hex_rejects_a_non_hex_digit :: proc(t: ^testing.T) {
	// Given
	hex := "zzzzzz"

	// When
	_, ok := color_from_hex(hex)

	// Then
	testing.expect_value(t, ok, false)
}

@(test)
color_to_hex_writes_lowercase_rgb :: proc(t: ^testing.T) {
	// Given
	color := Color{26, 43, 60, 255}

	// When
	hex := color_to_hex(color, .RGB, context.allocator)
	defer delete(hex, context.allocator)

	// Then
	testing.expect_value(t, hex, "#1a2b3c")
}

@(test)
color_to_hex_with_alpha_writes_four_pairs :: proc(t: ^testing.T) {
	// Given a color with a partial alpha
	color := Color{26, 43, 60, 128}

	// When
	hex := color_to_hex(color, .RGBA, context.allocator)
	defer delete(hex, context.allocator)

	// Then
	testing.expect_value(t, hex, "#1a2b3c80")
}

@(test)
color_from_hsla_primary_red_is_full_red :: proc(t: ^testing.T) {
	// Given hue 0, full saturation, half lightness
	color := color_from_hsla(0, 1, 0.5, 1)

	// When/Then
	testing.expect_value(t, color, Color{255, 0, 0, 255})
}

@(test)
color_from_hsla_wraps_negative_hue :: proc(t: ^testing.T) {
	// Given hue minus 120, which is the same as 240
	color := color_from_hsla(-120, 1, 0.5, 1)

	// When/Then
	testing.expect_value(t, color, Color{0, 0, 255, 255})
}

@(test)
color_from_hsla_clamps_saturation_and_alpha :: proc(t: ^testing.T) {
	// Given out of range saturation and alpha
	color := color_from_hsla(0, 2, 0.5, 2)

	// When/Then
	testing.expect_value(t, color, Color{255, 0, 0, 255})
}

@(test)
color_to_hsla_primary_blue_is_240_degrees :: proc(t: ^testing.T) {
	// Given
	color := Color{0, 0, 255, 255}

	// When
	hue, saturation, lightness, alpha := color_to_hsla(color)

	// Then
	testing.expectf(t, abs(hue - 240) < 0.001, "hue was %v", hue)
	testing.expectf(t, abs(saturation - 1) < 0.001, "saturation was %v", saturation)
	testing.expectf(t, abs(lightness - 0.5) < 0.001, "lightness was %v", lightness)
	testing.expectf(t, abs(alpha - 1) < 0.001, "alpha was %v", alpha)
}

@(test)
color_to_hsla_of_transparent_black_keeps_zero_alpha :: proc(t: ^testing.T) {
	// Given
	color := COLOR_TRANSPARENT

	// When
	hue, saturation, lightness, alpha := color_to_hsla(color)

	// Then
	testing.expect_value(t, hue, f32(0))
	testing.expect_value(t, saturation, f32(0))
	testing.expect_value(t, lightness, f32(0))
	testing.expect_value(t, alpha, f32(0))
}

@(test)
color_hsla_round_trip_keeps_the_color :: proc(t: ^testing.T) {
	// Given a color that maps cleanly to HSL
	color := Color{64, 128, 192, 200}

	// When
	hue, saturation, lightness, alpha := color_to_hsla(color)
	round_trip := color_from_hsla(hue, saturation, lightness, alpha)

	// Then
	testing.expect_value(t, round_trip, color)
}
