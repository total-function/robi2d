// Package smoke_probe is the shared runtime smoke probe. It runs on desktop,
// web, and Android. It checks asset loads, the audio clip reader, saves, touch,
// the two Back button modes, rendering, and clean shutdown.
package smoke_probe

import "core:fmt"
import "robi2d:engine"
import "robi2d:engine_runtime"

// PROBE_WIDTH is the default window width.
PROBE_WIDTH :: 720
// PROBE_HEIGHT is the default window height.
PROBE_HEIGHT :: 1280
// PROBE_TITLE is the window title.
PROBE_TITLE :: "Robi2D Smoke Probe"
// PROBE_SAVE_APP names the save directory under the save root.
PROBE_SAVE_APP :: "smoke_probe"
// PROBE_SAVE_FILE names the save file.
PROBE_SAVE_FILE :: "probe.json"
// PROBE_RED fills the top-left quadrant and the failure frame.
PROBE_RED :: engine.Color{255, 0, 0, 255}
// PROBE_GREEN fills the top-right quadrant.
PROBE_GREEN :: engine.Color{0, 255, 0, 255}
// PROBE_BLUE fills the bottom-left quadrant.
PROBE_BLUE :: engine.Color{0, 0, 255, 255}
// PROBE_WHITE fills the bottom-right quadrant.
PROBE_WHITE :: engine.Color{255, 255, 255, 255}

// Probe_Save is the value stored in the save check.
Probe_Save :: struct {
	// value is the saved integer.
	value: int,
}

// engine_state holds the engine services for the probe.
engine_state: engine.Engine_State
// probe_texture is the loaded image, or TEXTURE_NONE when the load failed.
probe_texture: engine.Texture
// probe_has_texture is true when probe_texture can be drawn and destroyed.
probe_has_texture: bool
// probe_failed is true when any check failed, so drawing uses the red frame.
probe_failed: bool
// probe_touch_logged is true after the first touch marker prints.
probe_touch_logged: bool
// probe_escape_logged is true after the first Escape marker prints.
probe_escape_logged: bool
// probe_frame_logged is true after the first frame marker prints.
probe_frame_logged: bool
// probe_quit is true after the second Escape requests a clean exit.
probe_quit: bool
// screenshot_args holds the parsed native screenshot request.
screenshot_args: engine.Screenshot_Args
// screenshot_frame counts frames until screenshot_args.frame.
screenshot_frame: int
// screenshot_done is true after a capture attempt, so step can exit.
screenshot_done: bool

// init starts the engine and runs every check before printing the ready marker.
init :: proc() {
	screenshot_args = engine.screenshot_parse_args()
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
	smoke_probe_check_image()
	smoke_probe_check_audio()
	smoke_probe_check_save()
	engine_runtime.platform_init(&engine_state)
	fmt.println("smoke ready")
}

// smoke_probe_fail records one failed check and keeps the app running.
smoke_probe_fail :: proc(reason: string) {
	probe_failed = true
	fmt.printfln("smoke failure: %s", reason)
}

// smoke_probe_check_image loads the probe texture for the active target.
smoke_probe_check_image :: proc() {
	texture: engine.Texture
	load_err: engine.Asset_Error
	when ODIN_OS == .JS {
		texture, load_err = engine.texture_load_from_bytes(#load("assets/pack/probe.png"))
	} else when ODIN_OS == .Linux && ODIN_PLATFORM_SUBTARGET == .Android {
		texture, load_err = engine.texture_load_from_file("assets/pack/probe.png")
	} else {
		texture, load_err = engine.texture_load_from_file("game/smoke_probe/assets/pack/probe.png")
	}
	if !engine.asset_error_ok(load_err) {
		smoke_probe_fail("image load")
		return
	}
	probe_texture = texture
	probe_has_texture = true
	fmt.println("smoke image ok")
}

// smoke_probe_check_audio decodes, plays, and releases the probe clip.
smoke_probe_check_audio :: proc() {
	clip: engine.Audio_Clip
	clip_err: engine.Asset_Error
	when ODIN_OS == .JS {
		clip, clip_err = engine.audio_clip_load_from_bytes(#load("assets/pack/probe.wav"))
	} else when ODIN_OS == .Linux && ODIN_PLATFORM_SUBTARGET == .Android {
		clip, clip_err = engine.audio_clip_load_from_file("assets/pack/probe.wav")
	} else {
		clip, clip_err = engine.audio_clip_load_from_file("game/smoke_probe/assets/pack/probe.wav")
	}
	if !engine.asset_error_ok(clip_err) {
		smoke_probe_fail("audio clip load")
		return
	}
	sound, sound_err := engine.audio_sound_create_from_audio_clip(clip)
	if !engine.asset_error_ok(sound_err) {
		engine.audio_clip_destroy(clip)
		smoke_probe_fail("audio sound create")
		return
	}
	engine.audio_sound_play(sound)
	fmt.println("smoke audio ok")
	engine.audio_sound_destroy(sound)
	engine.audio_clip_destroy(clip)
}

// smoke_probe_check_save writes and reads back the probe save value.
smoke_probe_check_save :: proc() {
	path, path_err := engine.save_path(PROBE_SAVE_APP, PROBE_SAVE_FILE)
	if !engine.save_error_ok(path_err) {
		smoke_probe_fail("save path")
		return
	}
	write_err := engine.save_write_file(path, Probe_Save{value = 42}, 1)
	if !engine.save_error_ok(write_err) {
		smoke_probe_fail("save write")
		return
	}
	read_back: Probe_Save
	version, read_err := engine.save_read_file(path, &read_back, 1)
	if !engine.save_error_ok(read_err) || version != 1 || read_back.value != 42 {
		smoke_probe_fail("save read")
		return
	}
	when ODIN_OS == .JS {
		fmt.printfln("smoke save ok: %s", path)
	} else {
		cwd, cwd_err := smoke_probe_cwd_get()
		if cwd_err != nil {
			fmt.printfln("smoke save ok: %s", path)
			return
		}
		fmt.printfln("smoke save ok: %s cwd=%s", path, cwd)
	}
}

// step runs one frame and returns false on quit or a finished screenshot.
step :: proc() -> bool {
	if !engine.engine_update() {
		return false
	}
	engine.engine_state_update(&engine_state)
	engine_runtime.platform_update(&engine_state)
	smoke_probe_read_events()
	smoke_probe_read_touches()
	if probe_quit {
		return false
	}
	smoke_probe_draw()

	screenshot_frame += 1
	if screenshot_args.enabled && !screenshot_done && screenshot_frame >= screenshot_args.frame {
		if engine.screenshot_capture(screenshot_args.path) {
			engine.logger_infof("screenshot: wrote %s", screenshot_args.path)
		} else {
			engine.logger_error("screenshot: capture failed")
		}
		screenshot_done = true
	}
	engine.screen_present()
	if !probe_frame_logged {
		probe_frame_logged = true
		size := engine.screen_get_physical_size()
		fmt.printfln("smoke frame ok: %.1fx%.1f", size.x, size.y)
	}
	if screenshot_done {
		return false
	}
	free_all(context.temp_allocator)
	return true
}

// smoke_probe_read_events logs the first Escape and quits on the second.
smoke_probe_read_events :: proc() {
	for event in engine.event_get_events() {
		#partial switch event_variant in event {
		case engine.Event_Key_Went_Down:
			if event_variant.key != .Escape {
				continue
			}
			if !probe_escape_logged {
				probe_escape_logged = true
				fmt.println("smoke escape ok")
			} else if !probe_quit {
				probe_quit = true
				fmt.println("smoke quit ok")
			}
			return
		}
	}
}

// smoke_probe_read_touches logs the first touch down.
smoke_probe_read_touches :: proc() {
	if probe_touch_logged {
		return
	}
	for touch in engine.touch_get_all() {
		if !touch.went_down {
			continue
		}
		probe_touch_logged = true
		fmt.printfln("smoke touch ok: %.1f %.1f", touch.position.x, touch.position.y)
		return
	}
}

// smoke_probe_draw draws the red failure frame or the four color quadrants.
smoke_probe_draw :: proc() {
	if probe_failed {
		engine.screen_clear(PROBE_RED)
		return
	}
	size := engine.screen_get_size()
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

// shutdown releases engine resources and prints the shutdown marker.
shutdown :: proc() {
	if probe_has_texture {
		engine.texture_destroy(probe_texture)
	}
	engine.ui_destroy(&engine_state.ui)
	engine.arena_destroy(&engine_state.scene_arena)
	engine.arena_destroy(&engine_state.gameplay_arena)
	engine_runtime.platform_shutdown()
	engine.window_destroy(&engine_state.window)
	engine.engine_shutdown()
	fmt.println("smoke shutdown ok")
}

// main runs the probe through the engine runtime.
main :: proc() {
	engine_runtime.run({init = init, step = step, shutdown = shutdown}, {})
}
