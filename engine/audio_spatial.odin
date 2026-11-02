package engine

// Audio_Spatial_Placement is the pan and distance attenuation for one sound.
Audio_Spatial_Placement :: struct {
	// pan ranges from -1 (left) to 1 (right). A source at the listener is 0.
	pan:         f32,
	// attenuation ranges from 0 (silent) to 1 (full volume).
	attenuation: f32,
}

// audio_spatial_placement computes a pan and an attenuation for a source heard
// from a listener. The formula is:
//
//	distance    = length(source - listener)
//	attenuation = 1 - distance / max_distance, clamped to 0 to 1
//	pan         = (source.x - listener.x) / max_distance, clamped to -1 to 1
//
// A source at the listener is centered at full volume. A source at or beyond
// `max_distance` is silent. Only the x offset changes the pan; the y offset
// changes the distance only. A zero or negative `max_distance` returns silence
// and a centered pan.
audio_spatial_placement :: proc(
	listener_position: Vec2,
	source_position: Vec2,
	max_distance: f32,
) -> Audio_Spatial_Placement {
	if max_distance <= 0 {
		return {}
	}

	offset := source_position - listener_position
	distance := vec_distance(listener_position, source_position)
	if distance <= 0 {
		return {pan = 0, attenuation = 1}
	}

	pan := clamp(offset.x / max_distance, -1, 1)
	if distance >= max_distance {
		return {pan = pan, attenuation = 0}
	}
	return {pan = pan, attenuation = 1 - distance / max_distance}
}

// audio_spatial_apply sets the sound volume and pan from a listener and a
// source position. `base_volume` is the volume the game wants at distance zero.
// The helper overwrites the tracked volume and pan, so pass `base_volume` again
// on every update instead of reading it back from the sound. It returns the
// placement it applied.
audio_spatial_apply :: proc(
	sound: ^Audio_Sound,
	listener_position: Vec2,
	source_position: Vec2,
	max_distance: f32,
	base_volume: f32,
) -> Audio_Spatial_Placement {
	placement := audio_spatial_placement(listener_position, source_position, max_distance)
	audio_sound_set_volume(sound, base_volume * placement.attenuation)
	audio_sound_set_pan(sound, placement.pan)
	return placement
}
