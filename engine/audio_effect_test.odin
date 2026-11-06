#+build !js
package engine

import "core:testing"

import k2 "../vendor/karl2d"

@(test)
audio_effect_gain_scales_both_channels :: proc(t: ^testing.T) {
	// Given a chunk with two stereo samples and a gain of 0.5
	samples := [2][2]k2.Audio_Sample{{0.8, -0.4}, {0.2, 1}}
	gain := Audio_Gain {
		gain = 0.5,
	}

	// When
	audio_effect_gain(samples[:], &gain)

	// Then both channels are halved
	testing.expect_value(t, samples[0][0], f32(0.4))
	testing.expect_value(t, samples[0][1], f32(-0.2))
	testing.expect_value(t, samples[1][0], f32(0.1))
	testing.expect_value(t, samples[1][1], f32(0.5))
}

@(test)
audio_effect_gain_of_one_leaves_samples_unchanged :: proc(t: ^testing.T) {
	// Given a chunk and a gain of 1
	samples := [2][2]k2.Audio_Sample{{0.8, -0.4}, {0.2, 0.6}}
	original := samples
	gain := Audio_Gain {
		gain = 1,
	}

	// When
	audio_effect_gain(samples[:], &gain)

	// Then the samples are unchanged
	testing.expect_value(t, samples, original)
}
