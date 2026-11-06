# Audio playback recipe

Goal: group sounds on buses, set their volume, and play a sound.

Create the buses once, after `engine_start`, and keep them in the game data:

```odin
Game_Data :: struct {
	music_bus: engine.Audio_Bus,
	sfx_bus:   engine.Audio_Bus,
	music:     engine.Audio_Sound,
	click:     engine.Audio_Sound,
	// ...
}

game_data.music_bus = engine.audio_bus_create()
game_data.sfx_bus = engine.audio_bus_create()
engine.audio_bus_set_volume(&game_data.music_bus, 0.8)
engine.audio_bus_set_volume(&game_data.sfx_bus, 0.8)
```

Load a sound and route it to a bus. The template ships no audio files, so use a
path from your own game:

```odin
click, err := engine.audio_sound_load_from_file("assets/click.wav")
if !engine.asset_error_ok(err) {
	engine.logger_warn("audio: click.wav failed to load")
} else {
	game_data.click = click
	engine.audio_sound_set_bus(&game_data.click, game_data.sfx_bus)
	engine.audio_sound_set_volume(&game_data.click, 0.7)
}
```

Play it when an action fires. This example uses the template's `Pause` action;
use one of your own action names:

```odin
if engine.input_action_went_down(
	game_data.action_map,
	&engine_state.input_manager,
	.Gameplay,
	.Pause,
) {
	engine.audio_sound_play(game_data.click)
}
```

For music, set loop before you play:

```odin
engine.audio_sound_set_loop(&game_data.music, true)
engine.audio_sound_set_bus(&game_data.music, game_data.music_bus)
engine.audio_sound_play(game_data.music)
```

`audio_clip_play(clip, volume, pan, pitch, bus)` plays a clip once with no
persistent handle. Use an `Audio_Sound` when you need pause, seek, loop, or a
volume change.

Destroy each sound and each bus during shutdown:

```odin
engine.audio_sound_destroy(game_data.click)
engine.audio_sound_destroy(game_data.music)
engine.audio_bus_destroy(&game_data.music_bus)
engine.audio_bus_destroy(&game_data.sfx_bus)
```

`audio_sound_load_from_file` creates a sound on the master bus. Call
`audio_sound_set_bus` to move it. It returns an `Asset_Error`; a failed load
leaves the sound at `Audio_Sound_None`.

Source: `engine/audio_bus.odin`, `engine/audio_sound.odin`,
`engine/audio_clip.odin`, and `game/_template/main.odin` (`init`, `shutdown`).
