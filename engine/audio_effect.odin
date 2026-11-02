package engine

import k2 "../vendor/karl2d"

// Audio_Gain holds the state of the built-in gain effect.
Audio_Gain :: struct {
	// gain multiplies both channels. Use 1 for no change and 0 for silence.
	gain: f32,
}

// audio_effect_gain multiplies both channels of each mixed sample by the
// `Audio_Gain.gain` value. Pass a pointer to an Audio_Gain as `user_data` to
// `audio_bus_set_effect`:
//
//	gain := engine.Audio_Gain { gain = 0.5 }
//	engine.audio_bus_set_effect(bus, engine.audio_effect_gain, &gain)
//
// The effect keeps its samples in the -1 to 1 range. It is a pure sample
// transform, so a test can call it without an audio device.
audio_effect_gain :: proc(samples: [][2]k2.Audio_Sample, user_data: rawptr) {
	if user_data == nil {
		return
	}

	gain := (^Audio_Gain)(user_data).gain
	for &sample in samples {
		sample[0] = clamp(sample[0] * gain, -1, 1)
		sample[1] = clamp(sample[1] * gain, -1, 1)
	}
}
