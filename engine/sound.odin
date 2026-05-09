package engine

import k2 "../vendor/karl2d"

Sound :: k2.Sound
Sound_None :: k2.SOUND_NONE

sound_load_from_file :: proc(filename: string) -> Sound {
	return k2.load_sound_from_file(filename)
}

sound_load_from_bytes :: proc(bytes: []byte) -> Sound {
	return k2.load_sound_from_bytes(bytes)
}

sound_load_from_bytes_raw :: proc(
	bytes: []u8,
	format: k2.Raw_Sound_Format,
	sample_rate: int,
	channels: k2.Audio_Channels,
) -> Sound {
	return k2.load_sound_from_bytes_raw(bytes, format, sample_rate, channels)
}

sound_create_from_audio_buffer :: proc(buffer: k2.Audio_Buffer) -> Sound {
	return k2.create_sound_from_audio_buffer(buffer)
}

sound_destroy :: proc(sound: Sound) {
	k2.destroy_sound(sound)
}

sound_play :: proc(sound: Sound) {
	k2.play_sound(sound)
}

sound_stop :: proc(sound: Sound) {
	k2.stop_sound(sound)
}

sound_is_playing :: proc(sound: Sound) -> bool {
	return k2.sound_is_playing(sound)
}

sound_set_volume :: proc(sound: Sound, volume: f32) {
	k2.set_sound_volume(sound, volume)
}

sound_set_pan :: proc(sound: Sound, pan: f32) {
	k2.set_sound_pan(sound, pan)
}

sound_set_pitch :: proc(sound: Sound, pitch: f32) {
	k2.set_sound_pitch(sound, pitch)
}

sound_set_loop :: proc(sound: Sound, loop: bool) {
	k2.set_sound_loop(sound, loop)
}