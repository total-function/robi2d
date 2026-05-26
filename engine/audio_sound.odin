package engine

import k2 "../vendor/karl2d"

Audio_Sound :: k2.Sound
Audio_Sound_None :: k2.SOUND_NONE

audio_sound_load_from_file :: proc(filename: string) -> Audio_Sound {
	return k2.load_sound_from_file(filename)
}

audio_sound_load_from_bytes :: proc(bytes: []byte) -> Audio_Sound {
	return k2.load_sound_from_bytes(bytes)
}

audio_sound_load_from_bytes_raw :: proc(
	bytes: []u8,
	format: Audio_Raw_Sound_Format,
	sample_rate: int,
	channels: Audio_Channels,
) -> Audio_Sound {
	return k2.load_sound_from_bytes_raw(bytes, format, sample_rate, channels)
}

audio_sound_create_from_audio_buffer :: proc(buffer: Audio_Buffer) -> Audio_Sound {
	return k2.create_sound_from_audio_buffer(buffer)
}

audio_sound_destroy :: proc(sound: Audio_Sound) {
	k2.destroy_sound(sound)
}

audio_sound_play :: proc(sound: Audio_Sound) {
	k2.play_sound(sound)
}

audio_sound_stop :: proc(sound: Audio_Sound) {
	k2.stop_sound(sound)
}

audio_sound_is_playing :: proc(sound: Audio_Sound) -> bool {
	return k2.sound_is_playing(sound)
}

audio_sound_set_volume :: proc(sound: Audio_Sound, volume: f32) {
	k2.set_sound_volume(sound, volume)
}

audio_sound_set_pan :: proc(sound: Audio_Sound, pan: f32) {
	k2.set_sound_pan(sound, pan)
}

audio_sound_set_pitch :: proc(sound: Audio_Sound, pitch: f32) {
	k2.set_sound_pitch(sound, pitch)
}

audio_sound_set_loop :: proc(sound: Audio_Sound, loop: bool) {
	k2.set_sound_loop(sound, loop)
}
