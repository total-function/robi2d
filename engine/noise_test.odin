#+build !js
package engine

import "core:testing"

@(test)
noise_value_2d_stays_in_range :: proc(t: ^testing.T) {
	// Given a sample grid with fractional and negative points
	for i in -20 ..= 20 {
		for j in -20 ..= 20 {
			x := f32(i) * 0.37
			y := f32(j) * 0.61

			// When sampling value noise
			value := noise_value_2d(123, x, y)

			// Then the result stays in [0, 1]
			testing.expect(t, value >= 0, "noise is below 0")
			testing.expect(t, value <= 1, "noise is above 1")
		}
	}
}

@(test)
noise_value_2d_same_inputs_repeat :: proc(t: ^testing.T) {
	// Given a seed and a fractional point
	seed := u32(77)
	x := f32(12.34)
	y := f32(-5.67)

	// When sampling the same point twice
	first := noise_value_2d(seed, x, y)
	second := noise_value_2d(seed, x, y)

	// Then the values match
	testing.expect_value(t, first, second)
}

@(test)
noise_value_2d_lattice_points_repeat :: proc(t: ^testing.T) {
	// Given a seed and an integer lattice point
	seed := u32(31)
	x := f32(3)
	y := f32(7)

	// When sampling the lattice point twice
	first := noise_value_2d(seed, x, y)
	second := noise_value_2d(seed, x, y)

	// Then the values match
	testing.expect_value(t, first, second)
}

@(test)
noise_value_2d_different_seeds_differ :: proc(t: ^testing.T) {
	// Given two seeds and a set of sample points
	// When sampling both seeds
	different := false
	for i in 0 ..< 8 {
		x := f32(i) * 1.7
		y := f32(3.2)
		if noise_value_2d(1, x, y) != noise_value_2d(2, x, y) {
			different = true
		}
	}

	// Then at least one point differs
	testing.expect(t, different, "two seeds produced the same values")
}

@(test)
noise_fbm_2d_stays_in_range :: proc(t: ^testing.T) {
	// Given a sample grid and several octave counts
	for octaves in 1 ..= 5 {
		for i in -10 ..= 10 {
			for j in -10 ..= 10 {
				x := f32(i) * 0.23
				y := f32(j) * 0.41

				// When sampling fractal noise
				value := noise_fbm_2d(9, x, y, octaves)

				// Then the result stays in [0, 1]
				testing.expect(t, value >= 0, "fractal noise is below 0")
				testing.expect(t, value <= 1, "fractal noise is above 1")
			}
		}
	}
}

@(test)
noise_fbm_2d_clamps_octaves_to_one :: proc(t: ^testing.T) {
	// Given a seed and a point
	seed := u32(4)
	x := f32(1.25)
	y := f32(8.5)

	// When requesting zero or negative octaves
	zero_octaves := noise_fbm_2d(seed, x, y, 0)
	negative_octaves := noise_fbm_2d(seed, x, y, -3)
	one_octave := noise_fbm_2d(seed, x, y, 1)

	// Then the result matches a single octave
	testing.expect_value(t, zero_octaves, one_octave)
	testing.expect_value(t, negative_octaves, one_octave)
}
