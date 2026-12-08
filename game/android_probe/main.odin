// Package android_probe is the Android runtime probe. It checks APK asset
// reads, saves under app storage, the audio clip reader, touch, the two Back
// button modes, rendering, and clean shutdown. CI runs it on an emulator.
package android_probe

import "core:fmt"
import "core:os"
import "robi2d:engine"
import "robi2d:engine_runtime"

PROBE_WIDTH :: 720
PROBE_HEIGHT :: 1280
PROBE_TITLE :: "Robi2D Android Probe"
PROBE_SAVE_APP :: "android_probe"
PROBE_SAVE_FILE :: "probe.json"
PROBE_IMAGE :: "assets/pack/probe.png"
PROBE_AUDIO :: "assets/pack/probe.wav"
PROBE_RED :: engine.Color{255, 0, 0, 255}
PROBE_GREEN :: engine.Color{0, 255, 0, 255}
PROBE_BLUE :: engine.Color{0, 0, 255, 255}
PROBE_WHITE :: engine.Color{255, 255, 255, 255}

Probe_Save :: struct {
	value: int,
}

engine_state: engine.Engine_State
probe_texture: engine.Texture
probe_has_texture: bool
probe_touch_logged: bool
probe_escape_logged: bool
probe_frame_logged: bool
probe_quit: bool

init :: proc() {
	engine.engine_start(
		&engine_state,
		{
			width = PROBE_WIDTH,
			height = PROBE_HEIGHT,
			title = PROBE_TITLE,
			window_mode = .Windowed_Resizable,
			ui_theme = engine.DARK_THEME,
		},
	)
	engine.back_button_set_mode(.Escape)
	probe_check_image()
	probe_check_audio()
	probe_check_save()
	engine_runtime.platform_init(&engine_state)
	fmt.println("probe ready")
}

probe_check_image :: proc() {
	texture, err := engine.texture_load_from_file(PROBE_IMAGE)
	if !engine.asset_error_ok(err) {
		fmt.printfln("probe image failed: %v", err.kind)
		return
	}
	probe_texture = texture
	probe_has_texture = true
	fmt.println("probe image ok")
}

probe_check_audio :: proc() {
	clip, clip_err := engine.audio_clip_load_from_file(PROBE_AUDIO)
	if !engine.asset_error_ok(clip_err) {
		fmt.printfln("probe audio failed: clip %v", clip_err.kind)
		return
	}
	sound, sound_err := engine.audio_sound_create_from_audio_clip(clip)
	if !engine.asset_error_ok(sound_err) {
		engine.audio_clip_destroy(clip)
		fmt.printfln("probe audio failed: sound %v", sound_err.kind)
		return
	}
	engine.audio_sound_play(sound)
	fmt.println("probe audio ok")
	engine.audio_sound_destroy(sound)
	engine.audio_clip_destroy(clip)
}

probe_check_save :: proc() {
	path, path_err := engine.save_path(PROBE_SAVE_APP, PROBE_SAVE_FILE)
	if !engine.save_error_ok(path_err) {
		fmt.printfln("probe save failed: path %v", path_err.kind)
		return
	}
	write_err := engine.save_write_file(path, Probe_Save{value = 42}, 1)
	if !engine.save_error_ok(write_err) {
		fmt.printfln("probe save failed: write %v", write_err.kind)
		return
	}
	read_back: Probe_Save
	version, read_err := engine.save_read_file(path, &read_back, 1)
	if !engine.save_error_ok(read_err) || version != 1 || read_back.value != 42 {
		fmt.printfln(
			"probe save failed: read %v version %v value %v",
			read_err.kind,
			version,
			read_back.value,
		)
		return
	}
	cwd, cwd_err := os.getwd(context.temp_allocator)
	if cwd_err != nil {
		fmt.printfln("probe save ok: %s", path)
		return
	}
	fmt.printfln("probe save ok: %s cwd=%s", path, cwd)
}

step :: proc() -> bool {
	if !engine.engine_update() {
		return false
	}
	engine.engine_state_update(&engine_state)
	engine_runtime.platform_update(&engine_state)
	probe_read_events()
	probe_read_touches()
	if probe_quit {
		return false
	}
	probe_draw()
	engine.screen_present()
	if !probe_frame_logged {
		probe_frame_logged = true
		size := engine.screen_get_physical_size()
		fmt.printfln("probe frame ok: %.1fx%.1f", size.x, size.y)
	}
	free_all(context.temp_allocator)
	return true
}

probe_read_events :: proc() {
	for event in engine.event_get_events() {
		#partial switch event_variant in event {
		case engine.Event_Key_Went_Down:
			if event_variant.key != .Escape {
				continue
			}
			if !probe_escape_logged {
				probe_escape_logged = true
				fmt.println("probe escape ok")
			} else if !probe_quit {
				probe_quit = true
				fmt.println("probe quit ok")
			}
			return
		}
	}
}

probe_read_touches :: proc() {
	if probe_touch_logged {
		return
	}
	for touch in engine.touch_get_all() {
		if !touch.went_down {
			continue
		}
		probe_touch_logged = true
		fmt.printfln("probe touch ok: %.1f %.1f", touch.position.x, touch.position.y)
		return
	}
}

probe_draw :: proc() {
	size := engine.screen_get_physical_size()
	half := size / 2
	engine.screen_clear(engine.COLOR_BLACK)
	engine.shapes_draw_rectangle({x = 0, y = 0, w = half.x, h = half.y}, PROBE_RED)
	engine.shapes_draw_rectangle({x = half.x, y = 0, w = half.x, h = half.y}, PROBE_GREEN)
	engine.shapes_draw_rectangle({x = 0, y = half.y, w = half.x, h = half.y}, PROBE_BLUE)
	engine.shapes_draw_rectangle({x = half.x, y = half.y, w = half.x, h = half.y}, PROBE_WHITE)
	if probe_has_texture {
		engine.texture_draw(probe_texture, half)
	}
}

shutdown :: proc() {
	if probe_has_texture {
		engine.texture_destroy(probe_texture)
	}
	engine.ui_destroy(&engine_state.ui)
	engine.arena_destroy(&engine_state.scene_arena)
	engine.arena_destroy(&engine_state.gameplay_arena)
	engine.window_destroy(&engine_state.window)
	engine.engine_shutdown()
	fmt.println("probe shutdown ok")
}

main :: proc() {
	engine_runtime.run({init = init, step = step, shutdown = shutdown}, {})
}
