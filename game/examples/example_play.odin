package game

import "../../engine"
import "core:encoding/json"
import "core:fmt"
import "core:os"
import "core:path/filepath"
import "core:reflect"
import "core:slice"
import "core:strconv"

// A scenario drives a scene from a JSON file and writes a JSONL trace.
//
// The file names the scene, seed, frame limit, and key steps. The app applies a
// step before the scene update and records one trace line after it.
Example_Scenario :: struct {
	Scene:  string `json:"scene"`,
	Seed:   u64 `json:"seed"`,
	Frames: int `json:"frames"`,
	Steps:  []Example_Scenario_Step `json:"steps"`,
}

// One step changes the scripted keyboard at a frame. `held` replaces the held
// set. `pressed` and `released` apply to that frame only.
Example_Scenario_Step :: struct {
	Frame:    int `json:"frame"`,
	Held:     []string `json:"held"`,
	Pressed:  []string `json:"pressed"`,
	Released: []string `json:"released"`,
}

// A script file holds steps without a scene. It overrides the scenario steps.
Example_Script :: struct {
	Steps: []Example_Scenario_Step `json:"steps"`,
}

// Example_Play_Step is a resolved scenario step.
Example_Play_Step :: struct {
	frame:    int,
	held:     engine.Keyboard_Key_Set,
	pressed:  engine.Keyboard_Key_Set,
	released: engine.Keyboard_Key_Set,
}

// Example_Trace is one JSON line in the trace. Unused fields stay at zero.
Example_Trace :: struct {
	Scene:    string `json:"scene"`,
	Frame:    int `json:"frame"`,
	Paused:   bool `json:"paused"`,
	Finished: bool `json:"finished"`,
	Score:    int `json:"score"`,
	Health:   f32 `json:"health"`,
	Time:     f32 `json:"time"`,
	X:        f32 `json:"x"`,
	Y:        f32 `json:"y"`,
	Count:    int `json:"count"`,
}

// Play_Options holds the scripted run settings from the command line.
Example_Play_Options :: struct {
	scenario:    string,
	script:      string,
	trace:       string,
	frames:      int,
	seed:        u64,
	has_seed:    bool,
	fixed_delta: f32,
	frames_set:  bool,
}

example_play_options: Example_Play_Options
example_play_start_scene: Example_Id
example_play_has_start_scene: bool
example_play_steps: []Example_Play_Step
example_play_step_index: int
example_play_frame: int
example_play_elapsed: f32
example_play_held: engine.Keyboard_Key_Set
example_play_trace_bytes: [dynamic]u8

// example_play_parse_args reads the scripted run flags. Call it once in init.
example_play_parse_args :: proc() {
	args := engine.process_args()
	index := 1
	for index < len(args) {
		switch args[index] {
		case "--scenario":
			if index + 1 < len(args) {
				example_play_options.scenario = args[index + 1]
				index += 1
			}
		case "--script":
			if index + 1 < len(args) {
				example_play_options.script = args[index + 1]
				index += 1
			}
		case "--trace":
			if index + 1 < len(args) {
				example_play_options.trace = args[index + 1]
				index += 1
			}
		case "--frames":
			if index + 1 < len(args) {
				if value, ok := strconv.parse_int(args[index + 1]); ok {
					example_play_options.frames = max(value, 0)
					example_play_options.frames_set = true
				}
				index += 1
			}
		case "--seed":
			if index + 1 < len(args) {
				if value, ok := strconv.parse_u64(args[index + 1]); ok {
					example_play_options.seed = value
					example_play_options.has_seed = true
				}
				index += 1
			}
		case "--fixed-delta":
			if index + 1 < len(args) {
				if value, ok := strconv.parse_f32(args[index + 1]); ok && value > 0 {
					example_play_options.fixed_delta = value
				}
				index += 1
			}
		}
		index += 1
	}
	if example_play_options.scenario != "" {
		example_play_load_scenario(example_play_options.scenario)
	}
	if example_play_options.script != "" {
		example_play_load_script(example_play_options.script)
	}
	if example_play_options.frames == 0 &&
	   (example_play_options.scenario != "" || example_play_options.script != "") {
		example_play_options.frames = 600
	}
	if example_play_options.fixed_delta <= 0 &&
	   (example_play_has_start_scene || len(example_play_steps) > 0) {
		example_play_options.fixed_delta = 1.0 / 60.0
	}
	if example_play_options.trace != "" {
		example_play_open_trace()
	}
}

// example_play_list_examples prints every scene name and returns true when
// `--list-examples` is present.
example_play_list_examples :: proc() -> bool {
	for arg in engine.process_args() {
		if arg != "--list-examples" {
			continue
		}
		for id in Example_Id {
			fmt.println(id)
		}
		return true
	}
	return false
}

// example_play_seed returns the scripted seed, or the scene default.
example_play_seed :: proc(default_value: u64) -> u64 {
	if example_play_options.has_seed {
		return example_play_options.seed
	}
	return default_value
}

// example_play_advance_clock replaces the real frame time with a fixed step.
// Call it after engine_state_update. A scripted run then advances the same way
// on a fast machine and on a slow one.
example_play_advance_clock :: proc(engine_state: ^engine.Engine_State) {
	if example_play_options.fixed_delta <= 0 {
		return
	}
	engine_state.time.delta = example_play_options.fixed_delta
	example_play_elapsed += example_play_options.fixed_delta
	engine_state.time.elapsed = f64(example_play_elapsed)
}

// example_play_apply sets the scripted keyboard for the current frame. Call it
// after engine.input_begin.
example_play_apply :: proc(input_manager: ^engine.Input_Manager) {
	if len(example_play_steps) == 0 {
		return
	}

	pressed: engine.Keyboard_Key_Set
	released: engine.Keyboard_Key_Set
	for example_play_step_index < len(example_play_steps) {
		step := example_play_steps[example_play_step_index]
		if step.frame > example_play_frame {
			break
		}
		if step.frame < example_play_frame {
			example_play_step_index += 1
			continue
		}
		example_play_held = step.held
		pressed += step.pressed
		released += step.released
		example_play_step_index += 1
	}
	engine.input_script_apply(input_manager, example_play_held, pressed, released)
}

// example_play_record appends one trace line for the current frame.
example_play_record :: proc(data: ^Example_Data) {
	if example_play_options.trace == "" {
		return
	}
	trace := example_play_observe(data, example_play_frame)
	line, marshal_error := json.marshal(trace, allocator = context.temp_allocator)
	if marshal_error != nil {
		engine.logger_errorf("trace: encode frame %d failed", example_play_frame)
		return
	}
	append(&example_play_trace_bytes, ..line)
	append(&example_play_trace_bytes, '\n')
}

// example_play_observe reads the current scene state into a trace line.
example_play_observe :: proc(data: ^Example_Data, frame: int) -> Example_Trace {
	trace := Example_Trace {
		Scene  = "Launcher",
		Frame  = frame,
		Paused = data.paused,
	}
	scene := data.scene_manager.current_scene
	if scene == nil {
		return trace
	}
	id, has_scene := data.scene_manager.current_scene_id.?
	if !has_scene {
		return trace
	}
	trace.Scene = fmt.tprintf("%v", id)

	switch id {
	case .Launcher:
	case .Bullet_Heaven:
		scene_state := &scene.scene_data.(Bullet_Heaven_Scene_Data)
		world := &scene_state.world
		trace.Health = world.player_hp
		trace.Score = world.kills
		trace.Time = world.elapsed
		trace.X = world.player_pos.x
		trace.Y = world.player_pos.y
		trace.Finished = world.state == .Won || world.state == .Lost
	case .Auto_Chess:
		scene_state := &scene.scene_data.(Auto_Chess_Scene_Data)
		trace.Score = scene_state.rules.gold
		trace.Count = scene_state.rules.unit_count
		trace.Finished = scene_state.rules.phase == .Result
	case .Trials:
		scene_state := &scene.scene_data.(Trials_Scene_Data)
		center := trials_world_center(&scene_state.world)
		trace.X = center.x
		trace.Y = center.y
		trace.Time = scene_state.world.timer
		trace.Finished = scene_state.world.finished
	case .Factory:
		scene_state := &scene.scene_data.(Factory_Scene_Data)
		trace.Score = factory_grid_chest_total(&scene_state.grid)
		trace.Count = factory_grid_item_count(&scene_state.grid)
		trace.Time = f32(scene_state.grid.tick)
	case .Rts:
		scene_state := &scene.scene_data.(Rts_Scene_Data)
		trace.Score = rts_world_alive_count(&scene_state.world, .Player)
		trace.Count = rts_world_alive_count(&scene_state.world, .Enemy)
		trace.Time = scene_state.world.elapsed
		trace.Finished = scene_state.world.wave_sent
	case .Colony:
		scene_state := &scene.scene_data.(Colony_Scene_Data)
		world := &scene_state.world
		trace.Score = world.day
		trace.Count = colony_alive_count(world)
		trace.Time = world.day_time
		trace.Finished = world.day >= 2
	case .Four_X:
		scene_state := &scene.scene_data.(Four_X_Scene_Data)
		world := &scene_state.world
		trace.Score = world.turn
		trace.Count = four_x_alive_unit_count(world, .Player)
		trace.Time = f32(world.turn)
		trace.Finished = world.turn >= 11
	case .Bunnymark:
		scene_state := &scene.scene_data.(Bunnymark_Scene_Data)
		trace.Count = len(scene_state.world.bunnies)
	case .Platformer:
		scene_state := &scene.scene_data.(Platformer_Scene_Data)
		world := &scene_state.world
		trace.Finished = world.finished
		trace.X = world.player.position.x
		trace.Y = world.player.position.y
		trace.Score = world.coins
		trace.Count = world.checkpoints
		trace.Time = world.elapsed
	case .Physics_Puzzle:
		scene_state := &scene.scene_data.(Physics_Puzzle_Scene_Data)
		world := &scene_state.world
		crate := physics_puzzle_world_crate_position(world)
		trace.Finished = world.won
		trace.Score = world.attempts
		trace.Count = world.released ? 1 : 0
		trace.Time = world.elapsed
		trace.X = crate.x
		trace.Y = crate.y
	case .Tower_Defense:
		scene_state := &scene.scene_data.(Tower_Defense_Scene_Data)
		world := &scene_state.world
		trace.Score = world.waves_cleared
		trace.Finished = world.finished
		trace.Health = f32(world.lives)
		trace.Time = world.elapsed
		trace.Count = int(engine.object_pool_len(world.enemies))
	case .Roguelike:
		scene_state := &scene.scene_data.(Roguelike_Scene_Data)
		world := &scene_state.world
		trace.Finished = world.state != .Playing
		trace.Score = world.state == .Won ? 1 : 0
		trace.Health = f32(world.player.hp)
		trace.Count = roguelike_world_alive_monsters(world)
		trace.Time = f32(world.turn)
		trace.X = f32(world.player.position.x)
		trace.Y = f32(world.player.position.y)
	case .Stealth:
		scene_state := &scene.scene_data.(Stealth_Scene_Data)
		world := &scene_state.world
		trace.Finished = world.state != .Playing
		trace.Score = world.state == .Won ? 1 : 0
		trace.Count = world.vision_rays
		trace.Time = world.elapsed
		trace.X = world.player_position.x
		trace.Y = world.player_position.y
	case .Skeleton_Demo:
		scene_state := &scene.scene_data.(Skeleton_Demo_Scene_Data)
		trace.Time = engine.skeleton_time(&scene_state.skeleton)
		trace.Count = engine.skeleton_slot_count(&scene_state.skeleton)
		trace.Finished = engine.skeleton_is_finished(&scene_state.skeleton)
	}
	return trace
}

// example_play_write_trace saves the collected trace lines.
example_play_write_trace :: proc() {
	if example_play_options.trace == "" {
		return
	}
	if write_error := os.write_entire_file(
		example_play_options.trace,
		example_play_trace_bytes[:],
	); write_error != nil {
		engine.logger_errorf("trace %q: write failed", example_play_options.trace)
		return
	}
	engine.logger_infof("trace: wrote %s", example_play_options.trace)
}

// example_play_destroy frees the scripted run state.
example_play_destroy :: proc() {
	if len(example_play_steps) > 0 {
		delete(example_play_steps)
		example_play_steps = nil
	}
	if len(example_play_trace_bytes) > 0 {
		delete(example_play_trace_bytes)
		example_play_trace_bytes = nil
	}
}

@(private)
example_play_fail :: proc(message: string) {
	engine.logger_error(message)
	os.exit(1)
}

@(private)
example_play_open_trace :: proc() {
	directory := filepath.dir(example_play_options.trace)
	if len(directory) == 0 || directory == "." {
		return
	}
	if directory_error := os.make_directory_all(directory);
	   directory_error != nil && directory_error != .Exist {
		example_play_fail(
			fmt.tprintf("trace %q: cannot create the directory", example_play_options.trace),
		)
	}
}

@(private)
example_play_load_scenario :: proc(path: string) {
	bytes, read_error := os.read_entire_file(path, context.temp_allocator)
	if read_error != nil {
		example_play_fail(fmt.tprintf("scenario %q: cannot read the file", path))
		return
	}

	scenario: Example_Scenario
	if unmarshal_error := json.unmarshal(bytes, &scenario, allocator = context.temp_allocator);
	   unmarshal_error != nil {
		example_play_fail(fmt.tprintf("scenario %q: invalid JSON", path))
		return
	}

	if id, ok := reflect.enum_from_name(Example_Id, scenario.Scene); ok {
		example_play_start_scene = id
		example_play_has_start_scene = true
	} else {
		example_play_fail(fmt.tprintf("scenario %q: unknown scene %q", path, scenario.Scene))
		return
	}
	if scenario.Seed != 0 && !example_play_options.has_seed {
		example_play_options.seed = scenario.Seed
		example_play_options.has_seed = true
	}
	if scenario.Frames > 0 && !example_play_options.frames_set {
		example_play_options.frames = scenario.Frames
		example_play_options.frames_set = true
	}
	example_play_set_steps(scenario.Steps, path)
}

@(private)
example_play_load_script :: proc(path: string) {
	bytes, read_error := os.read_entire_file(path, context.temp_allocator)
	if read_error != nil {
		example_play_fail(fmt.tprintf("script %q: cannot read the file", path))
		return
	}

	script: Example_Script
	if unmarshal_error := json.unmarshal(bytes, &script, allocator = context.temp_allocator);
	   unmarshal_error != nil {
		example_play_fail(fmt.tprintf("script %q: invalid JSON", path))
		return
	}
	example_play_set_steps(script.Steps, path)
}

@(private)
example_play_set_steps :: proc(steps: []Example_Scenario_Step, path: string) {
	if len(steps) == 0 {
		return
	}
	slice.sort_by(steps, proc(a, b: Example_Scenario_Step) -> bool {
		return a.Frame < b.Frame
	})

	resolved := make([]Example_Play_Step, len(steps), context.allocator)
	for step, index in steps {
		resolved[index] = {
			frame    = step.Frame,
			held     = example_play_key_set(step.Held, path),
			pressed  = example_play_key_set(step.Pressed, path),
			released = example_play_key_set(step.Released, path),
		}
	}

	if len(example_play_steps) > 0 {
		delete(example_play_steps)
	}
	example_play_steps = resolved
}

@(private)
example_play_key_set :: proc(names: []string, path: string) -> engine.Keyboard_Key_Set {
	keys: engine.Keyboard_Key_Set
	for name in names {
		key, ok := reflect.enum_from_name(engine.Keyboard_Key, name)
		if !ok {
			example_play_fail(fmt.tprintf("%q: unknown key %q", path, name))
		}
		keys |= {key}
	}
	return keys
}
