package engine

import "core:math/rand"

// rand_float returns a random value in `[min, max)`. It swaps the bounds when
// `min` is greater than `max`. The caller owns and seeds `gen`. The same seed
// and the same call order give the same sequence.
rand_float :: proc(gen: ^rand.Generator, min, max: f32) -> f32 {
	low := min
	high := max
	if low > high {
		low, high = high, low
	}
	if low == high {
		return low
	}
	return rand.float32_range(low, high, gen^)
}

// rand_int returns a random integer in `[min, max]`, both ends included. It
// swaps the bounds when `min` is greater than `max`. The caller owns and seeds
// `gen`. The same seed and the same call order give the same sequence.
rand_int :: proc(gen: ^rand.Generator, min, max: int) -> int {
	low := min
	high := max
	if low > high {
		low, high = high, low
	}
	if low == high {
		return low
	}
	return low + rand.int_max(high - low + 1, gen^)
}

// rand_shuffle shuffles `values` in place. It returns early for fewer than two
// values. The caller owns and seeds `gen`. The same seed and the same call
// order give the same sequence.
rand_shuffle :: proc(gen: ^rand.Generator, values: []$T) {
	rand.shuffle(values, gen^)
}
