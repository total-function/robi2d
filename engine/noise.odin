package engine

import "core:math"

// This file uses value noise. Value noise stores one random value per integer
// lattice point and blends the four corners with a smooth curve. It is the
// smallest noise that gives smooth, deterministic output. Perlin and simplex
// add gradient or simplex math for no gain here.
//
// The noise uses no allocation. It depends only on the seed and the point.

// noise_value_2d returns smooth value noise in `[0, 1]` for the point `(x, y)`.
// The same seed and point always give the same value. Integer lattice points
// return the underlying lattice value.
noise_value_2d :: proc(seed: u32, x, y: f32) -> f32 {
	x0 := i32(math.floor(x))
	y0 := i32(math.floor(y))
	fx := x - f32(x0)
	fy := y - f32(y0)
	sx := _noise_fade(fx)
	sy := _noise_fade(fy)

	top := _noise_lerp(_noise_lattice(seed, x0, y0), _noise_lattice(seed, x0 + 1, y0), sx)
	bottom := _noise_lerp(
		_noise_lattice(seed, x0, y0 + 1),
		_noise_lattice(seed, x0 + 1, y0 + 1),
		sx,
	)
	return clamp(_noise_lerp(top, bottom, sy), 0, 1)
}

// noise_fbm_2d sums several octaves of value noise. Each octave doubles the
// frequency and halves the amplitude. It clamps `octaves` to at least 1 and
// returns a value in `[0, 1]`.
noise_fbm_2d :: proc(seed: u32, x, y: f32, octaves: int) -> f32 {
	count := max(octaves, 1)
	sum := f32(0)
	total_amplitude := f32(0)
	amplitude := f32(1)
	frequency := f32(1)
	for octave in 0 ..< count {
		octave_seed := seed + u32(octave) * 0x9e3779b9
		sum += noise_value_2d(octave_seed, x * frequency, y * frequency) * amplitude
		total_amplitude += amplitude
		amplitude *= 0.5
		frequency *= 2
	}
	if total_amplitude == 0 {
		return 0
	}
	return clamp(sum / total_amplitude, 0, 1)
}

@(private)
_noise_fade :: proc(t: f32) -> f32 {
	return t * t * t * (t * (t * 6 - 15) + 10)
}

@(private)
_noise_lerp :: proc(a, b, t: f32) -> f32 {
	return a + (b - a) * t
}

@(private)
_noise_lattice :: proc(seed: u32, x, y: i32) -> f32 {
	hash := _noise_hash(seed, x, y)
	return f32(hash >> 8) / f32(1 << 24)
}

@(private)
_noise_hash :: proc(seed: u32, x, y: i32) -> u32 {
	value := seed
	value = value ~ (u32(x) * 0x8da6b343)
	value = value ~ (u32(y) * 0xd8163841)
	value = value ~ (value >> 16)
	value *= 0x7feb352d
	value = value ~ (value >> 15)
	value *= 0x846ca68b
	value = value ~ (value >> 16)
	return value
}
