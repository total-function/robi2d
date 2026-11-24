package engine

import k2 "../vendor/karl2d"

// Audio_Effect_Proc processes one mixed chunk of a bus. The engine forwards it
// to karl2d. The callback runs on the audio thread.
Audio_Effect_Proc :: k2.Audio_Effect_Proc

// Audio_Bus groups sounds and streams before they reach the master bus. The
// struct tracks the volume and pan, because karl2d has no getters for them.
Audio_Bus :: struct {
	handle: k2.Audio_Bus,
	volume: f32,
	pan:    f32,
}

// AUDIO_BUS_MASTER is the bus every other bus and direct sound mixes into. Set
// its volume to control the game's master volume.
AUDIO_BUS_MASTER :: Audio_Bus {
	handle = k2.AUDIO_BUS_MASTER,
	volume = 1,
	pan    = 0,
}

// audio_bus_create makes a new bus with volume 1 and pan 0. karl2d falls back to
// the master bus when allocation fails.
audio_bus_create :: proc() -> Audio_Bus {
	return {handle = k2.create_audio_bus(), volume = 1, pan = 0}
}

// audio_bus_destroy frees a bus and moves its sounds back to the master bus. It
// leaves `bus` as AUDIO_BUS_MASTER. The master bus cannot be destroyed.
audio_bus_destroy :: proc(bus: ^Audio_Bus) {
	if bus.handle == k2.AUDIO_BUS_MASTER {
		return
	}
	k2.destroy_audio_bus(bus.handle)
	bus^ = AUDIO_BUS_MASTER
}

// audio_bus_set_volume sets the bus volume from 0 to 1 and stores the clamped
// value.
audio_bus_set_volume :: proc(bus: ^Audio_Bus, volume: f32) {
	bus.volume = clamp(volume, 0, 1)
	if _engine_initialized {
		k2.set_audio_bus_volume(bus.handle, bus.volume)
	}
}

// audio_bus_get_volume returns the volume last set through
// audio_bus_set_volume.
audio_bus_get_volume :: proc(bus: Audio_Bus) -> f32 {
	return bus.volume
}

// audio_bus_set_pan sets the bus pan from -1 (left) to 1 (right) and stores the
// clamped value.
audio_bus_set_pan :: proc(bus: ^Audio_Bus, pan: f32) {
	bus.pan = clamp(pan, -1, 1)
	k2.set_audio_bus_pan(bus.handle, bus.pan)
}

// audio_bus_get_pan returns the pan last set through audio_bus_set_pan.
audio_bus_get_pan :: proc(bus: Audio_Bus) -> f32 {
	return bus.pan
}

// audio_bus_set_effect runs `effect` on every chunk mixed into the bus. Pass a
// nil effect to remove it. `user_data` is handed to the effect on each call.
audio_bus_set_effect :: proc(bus: Audio_Bus, effect: Audio_Effect_Proc, user_data: rawptr = nil) {
	k2.set_audio_bus_effect(bus.handle, effect, user_data)
}
