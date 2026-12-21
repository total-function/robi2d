package game

import "../../engine"
import "base:runtime"
import "core:fmt"
import "core:math"

// SKELETON_DEMO_CLIP_IDLE is the looping clip the scene plays while the hero
// stands still.
SKELETON_DEMO_CLIP_IDLE :: "idle"
// SKELETON_DEMO_CLIP_WALK is the looping clip the scene plays while the hero
// moves.
SKELETON_DEMO_CLIP_WALK :: "walk"
// SKELETON_DEMO_CLIP_SLASH is the one-shot clip the scene plays on a slash.
SKELETON_DEMO_CLIP_SLASH :: "slash"
// SKELETON_DEMO_CAMERA_TARGET centers the stage on screen.
SKELETON_DEMO_CAMERA_TARGET :: engine.Vec2{0, 0}
// SKELETON_DEMO_HERO_POSITION puts the hero root on the stage, with the feet on
// the floor line.
SKELETON_DEMO_HERO_POSITION :: engine.Vec2{0, 172}
// SKELETON_DEMO_FLOOR_Y is the world y of the floor line under the hero.
SKELETON_DEMO_FLOOR_Y :: f32(210)
// SKELETON_DEMO_MAX_DELTA caps one animation step in seconds.
SKELETON_DEMO_MAX_DELTA :: f32(1.0 / 30.0)
// SKELETON_DEMO_MOVE_SPEED is the hero walk speed in world pixels per second.
SKELETON_DEMO_MOVE_SPEED :: f32(120)
// SKELETON_DEMO_MIN_X and SKELETON_DEMO_MAX_X keep the hero on the stage.
SKELETON_DEMO_MIN_X :: f32(-320)
SKELETON_DEMO_MAX_X :: f32(320)
// SKELETON_DEMO_SLASH_DURATION matches the slash clip length in the rig.
SKELETON_DEMO_SLASH_DURATION :: f32(0.5)
// SKELETON_DEMO_IK_RAMP is the time in seconds the sword arm takes to blend
// from the clip pose to the mouse aim.
SKELETON_DEMO_IK_RAMP :: f32(0.15)
// SKELETON_DEMO_SWORD_REACH is the blade length from the wrist toward the tip.
SKELETON_DEMO_SWORD_REACH :: f32(30)
// SKELETON_DEMO_SLASH_IK_FADE is the time in seconds the aim blends out when a
// slash starts, so the arm does not snap from the aim to the first slash pose.
SKELETON_DEMO_SLASH_IK_FADE :: f32(0.1)
// SKELETON_DEMO_IK_BEND picks the side the sword elbow bends toward.
SKELETON_DEMO_IK_BEND :: f32(-1)
// SKELETON_DEMO_GAMEPAD_AIM_DISTANCE is how far the right stick target sits
// from the hero in world pixels.
SKELETON_DEMO_GAMEPAD_AIM_DISTANCE :: f32(100)

// Skeleton_Demo_Clip names the clip the scene asked the rig to play.
Skeleton_Demo_Clip :: enum {
	Idle,
	Walk,
	Slash,
}

// Skeleton_Demo_Action is the one-shot input chosen for this frame.
Skeleton_Demo_Action :: enum {
	None,
	Slash,
	Reset,
}

// Skeleton_Demo_Scene_Data holds the loaded rig, the hero position, and the
// fallback clock.
Skeleton_Demo_Scene_Data :: struct {
	// skeleton is the compiled hero rig. A zero value draws the shape fallback.
	skeleton:           engine.Skeleton,
	// hero_position is the world position of the hero root.
	hero_position:      engine.Vec2,
	// facing is 1 when the hero faces right and -1 when the hero faces left.
	facing:             f32,
	// current_clip is the clip the scene last asked the rig to play.
	current_clip:       Skeleton_Demo_Clip,
	// slash_timer counts down the one-shot slash clip in seconds.
	slash_timer:        f32,
	// upper_bone and lower_bone are the sword arm chain, or -1 when missing.
	upper_bone:         int,
	lower_bone:         int,
	// ik_weight blends the clip pose (0) to the mouse aim (1).
	ik_weight:          f32,
	// slash_fade blends the aim out at the start of a slash.
	slash_fade:         f32,
	// aim_active turns on the sword aim when the mouse or right stick is active.
	aim_active:         bool,
	// aim_from_gamepad uses aim_direction instead of the mouse when true.
	aim_from_gamepad:   bool,
	// aim_direction is the last normalized right stick aim vector.
	aim_direction:      engine.Vec2,
	// clock advances every update and drives the shape fallback.
	clock:              f32,
	// event_count counts the events polled since the last reset.
	event_count:        int,
	// camera_initialized sets the camera once on the first update.
	camera_initialized: bool,
}

// skeleton_demo_scene_init loads the compiled rig from the embedded bytes.
skeleton_demo_scene_init :: proc(
	scene_data: ^Example_Scene_Data,
	game_data: ^Example_Data,
	allocator: runtime.Allocator,
) {
	scene := &scene_data.(Skeleton_Demo_Scene_Data)
	scene^ = {}
	scene.hero_position = SKELETON_DEMO_HERO_POSITION
	scene.facing = 1
	scene.upper_bone = -1
	scene.lower_bone = -1

	bytes, found := example_asset_bytes(EXAMPLE_SKELETON_RIG)
	if !found {
		engine.logger_warnf("skeleton demo: cannot read %s", EXAMPLE_SKELETON_RIG)
		return
	}
	skeleton, err := engine.skeleton_load_from_bytes(bytes, allocator)
	if err != .None {
		engine.logger_warnf(
			"skeleton demo: %s: %s",
			EXAMPLE_SKELETON_RIG,
			engine.skeleton_error_string(err),
		)
		return
	}
	scene.skeleton = skeleton
	scene.upper_bone = _skeleton_demo_scene_bone_index(&scene.skeleton, "arm_upper")
	scene.lower_bone = _skeleton_demo_scene_bone_index(&scene.skeleton, "arm_lower")
	_skeleton_demo_scene_play(scene, .Idle)
}

// skeleton_demo_scene_update moves the hero, picks a clip, and drains events.
skeleton_demo_scene_update :: proc(
	scene_data: ^Example_Scene_Data,
	game_data: ^Example_Data,
	engine_state: ^engine.Engine_State,
) {
	scene := &scene_data.(Skeleton_Demo_Scene_Data)
	if !scene.camera_initialized {
		engine_state.camera.target = SKELETON_DEMO_CAMERA_TARGET
		engine_state.camera.zoom = 1
		engine_state.camera.mode = .Static
		scene.camera_initialized = true
	}

	delta_time := min(engine_state.time.delta, SKELETON_DEMO_MAX_DELTA)
	input := &engine_state.input_manager
	left_held :=
		engine.keyboard_key_is_held(input, .Gameplay, .A) ||
		engine.keyboard_key_is_held(input, .Gameplay, .Left)
	right_held :=
		engine.keyboard_key_is_held(input, .Gameplay, .D) ||
		engine.keyboard_key_is_held(input, .Gameplay, .Right)
	gamepad_move := example_gamepad_move(input)
	direction := _skeleton_demo_scene_direction(left_held, right_held, gamepad_move.x)

	reset_pressed :=
		engine.keyboard_key_went_down(input, .Gameplay, .R) ||
		example_gamepad_button_went_down(input, .Left_Shoulder)
	slash_pressed :=
		engine.keyboard_key_went_down(input, .Gameplay, .Space) ||
		engine.keyboard_key_went_down(input, .Gameplay, .J) ||
		example_gamepad_button_went_down(input, .Right_Face_Down) ||
		example_gamepad_button_went_down(input, .Right_Face_Left)
	switch _skeleton_demo_scene_action(reset_pressed, slash_pressed) {
	case .Reset:
		_skeleton_demo_scene_reset(scene, game_data)
	case .Slash:
		_skeleton_demo_scene_slash(scene, game_data)
	case .None:
	}

	scene.hero_position = _skeleton_demo_scene_move(scene.hero_position, direction, delta_time)
	if direction != 0 {
		scene.facing = direction > 0 ? 1 : -1
	}
	right_stick_aim := _skeleton_demo_scene_right_stick_aim(
		example_gamepad_axis(input, .Right_Stick_X),
		example_gamepad_axis(input, .Right_Stick_Y),
	)
	if engine.mouse_get_delta() != {} {
		scene.aim_active = true
		scene.aim_from_gamepad = false
	} else if right_stick_aim != {} {
		scene.aim_active = true
		scene.aim_from_gamepad = true
		scene.aim_direction = right_stick_aim
	} else if !scene.aim_active && engine.mouse_get_position() != {} {
		scene.aim_active = true
		scene.aim_from_gamepad = false
	}
	if scene.current_clip == .Slash {
		scene.slash_timer -= delta_time
		scene.slash_fade = max(scene.slash_fade - delta_time / SKELETON_DEMO_SLASH_IK_FADE, 0)
		if scene.slash_timer <= 0 {
			_skeleton_demo_scene_resume(scene, direction)
		}
	} else if direction != 0 {
		if scene.current_clip != .Walk {
			_skeleton_demo_scene_play(scene, .Walk)
		}
	} else if scene.current_clip != .Idle {
		_skeleton_demo_scene_play(scene, .Idle)
	}

	if delta_time > 0 {
		scene.clock += delta_time
	}
	engine.skeleton_update(&scene.skeleton, delta_time)
	for {
		event, found := engine.skeleton_poll_event(&scene.skeleton)
		if !found {
			break
		}
		scene.event_count += 1
		switch event.name {
		case "slash":
			example_play_sfx(game_data, game_data.assets.hit, 0.6)
		case "step":
			example_play_sfx(game_data, game_data.assets.click, 0.35)
		}
		engine.logger_infof("skeleton demo: %q at %.2f s", event.name, event.time)
	}

	aim_weight := scene.ik_weight
	if scene.current_clip == .Slash {
		aim_weight *= scene.slash_fade
	} else if scene.aim_active {
		scene.ik_weight = min(scene.ik_weight + delta_time / SKELETON_DEMO_IK_RAMP, 1)
		aim_weight = scene.ik_weight
	} else {
		scene.ik_weight = 0
		aim_weight = 0
	}

	if scene.aim_active && scene.upper_bone >= 0 && scene.lower_bone >= 0 && aim_weight > 0 {
		shoulder, _, _ := engine.skeleton_bone_world_transform(&scene.skeleton, scene.upper_bone)
		world_target := engine.mouse_get_world_position(&engine_state.camera)
		if scene.aim_from_gamepad {
			world_target = _skeleton_demo_scene_gamepad_aim_world_target(
				scene.hero_position,
				scene.aim_direction,
			)
		}
		// The skeleton pose is in rig space, and skeleton_draw adds the hero
		// position. Move the aim into the same space, mirroring x when the draw
		// flips the pose.
		rig_aim := _skeleton_demo_scene_rig_aim(scene.hero_position, scene.facing, world_target)
		_ = engine.skeleton_ik_two_bone(
			&scene.skeleton,
			scene.upper_bone,
			scene.lower_bone,
			_skeleton_demo_scene_aim_target(shoulder, rig_aim),
			SKELETON_DEMO_IK_BEND,
			aim_weight,
		)
	}

	game_data.debug_stats.sprites = engine.skeleton_slot_count(&scene.skeleton)
}

// skeleton_demo_scene_draw draws the stage, the hero, and the HUD.
skeleton_demo_scene_draw :: proc(
	scene_data: ^Example_Scene_Data,
	game_data: ^Example_Data,
	engine_state: ^engine.Engine_State,
) {
	scene := &scene_data.(Skeleton_Demo_Scene_Data)
	engine.camera_begin(engine_state.camera)
	_skeleton_demo_scene_draw_stage()
	_skeleton_demo_scene_draw_shadow(scene.hero_position.x)
	if engine.skeleton_slot_count(&scene.skeleton) > 0 && game_data.assets.has_skeleton_atlas {
		engine.skeleton_draw(
			&scene.skeleton,
			game_data.assets.skeleton_atlas,
			scene.hero_position,
			flip = scene.facing < 0 ? .Horizontal : .None,
		)
	} else {
		_skeleton_demo_scene_draw_fallback(scene)
	}
	engine.camera_end()
	_skeleton_demo_scene_draw_hud(&engine_state.ui.ctx, scene, game_data)
}

// skeleton_demo_scene_destroy frees the loaded rig.
skeleton_demo_scene_destroy :: proc(scene_data: ^Example_Scene_Data, game_data: ^Example_Data) {
	scene := &scene_data.(Skeleton_Demo_Scene_Data)
	engine.skeleton_destroy(&scene.skeleton)
}

// skeleton_demo_scene_create returns the skeleton demo scene.
skeleton_demo_scene_create :: proc() -> engine.Scene(Example_Scene_Data, Example_Data) {
	return {
		scene_data = Skeleton_Demo_Scene_Data{},
		scene_init = skeleton_demo_scene_init,
		scene_update = skeleton_demo_scene_update,
		scene_draw = skeleton_demo_scene_draw,
		scene_destroy = skeleton_demo_scene_destroy,
	}
}

// _skeleton_demo_scene_play selects a clip and restarts it at time 0.
@(private)
_skeleton_demo_scene_play :: proc(scene: ^Skeleton_Demo_Scene_Data, clip: Skeleton_Demo_Clip) {
	scene.current_clip = clip
	name := _skeleton_demo_scene_clip_name(clip)
	if !engine.skeleton_play(&scene.skeleton, name) {
		engine.logger_warnf("skeleton demo: clip %q is missing", name)
	}
}

// _skeleton_demo_scene_resume returns to the clip that fits the current move.
@(private)
_skeleton_demo_scene_resume :: proc(scene: ^Skeleton_Demo_Scene_Data, direction: f32) {
	scene.slash_timer = 0
	scene.slash_fade = 0
	scene.ik_weight = 0
	if direction != 0 {
		_skeleton_demo_scene_play(scene, .Walk)
	} else {
		_skeleton_demo_scene_play(scene, .Idle)
	}
}

// _skeleton_demo_scene_slash starts the one-shot slash clip.
@(private)
_skeleton_demo_scene_slash :: proc(scene: ^Skeleton_Demo_Scene_Data, game_data: ^Example_Data) {
	if scene.current_clip == .Slash {
		return
	}
	_skeleton_demo_scene_play(scene, .Slash)
	scene.slash_timer = SKELETON_DEMO_SLASH_DURATION
	scene.slash_fade = 1
	example_play_sfx(game_data, game_data.assets.click, 0.4)
}

// _skeleton_demo_scene_reset puts the hero back on the center mark.
@(private)
_skeleton_demo_scene_reset :: proc(scene: ^Skeleton_Demo_Scene_Data, game_data: ^Example_Data) {
	scene.hero_position = SKELETON_DEMO_HERO_POSITION
	scene.slash_timer = 0
	scene.slash_fade = 0
	scene.ik_weight = 0
	scene.clock = 0
	scene.event_count = 0
	scene.aim_from_gamepad = false
	scene.aim_direction = {}
	_skeleton_demo_scene_play(scene, .Idle)
	example_play_sfx(game_data, game_data.assets.click, 0.5)
}

// _skeleton_demo_scene_direction combines held keys and the gamepad x axis into
// a clamped walk direction.
@(private)
_skeleton_demo_scene_direction :: proc(left_held, right_held: bool, gamepad_x: f32 = 0) -> f32 {
	keyboard: f32
	if left_held != right_held {
		keyboard = left_held ? -1 : 1
	}
	return clamp(keyboard + gamepad_x, -1, 1)
}

// _skeleton_demo_scene_action picks the one-shot action for this frame. Reset
// wins over slash when both arrive together.
@(private)
_skeleton_demo_scene_action :: proc(reset_pressed, slash_pressed: bool) -> Skeleton_Demo_Action {
	if reset_pressed {
		return .Reset
	}
	if slash_pressed {
		return .Slash
	}
	return .None
}

// _skeleton_demo_scene_right_stick_aim applies the deadzone and normalizes the
// right stick aim vector. It returns a zero vector inside the deadzone.
@(private)
_skeleton_demo_scene_right_stick_aim :: proc(x, y: f32) -> engine.Vec2 {
	if abs(x) < EXAMPLE_GAMEPAD_DEADZONE && abs(y) < EXAMPLE_GAMEPAD_DEADZONE {
		return {}
	}
	aim := engine.Vec2{x, y}
	if engine.vec_length_squared(aim) <= 0 {
		return {}
	}
	return engine.vec_normalize(aim)
}

// _skeleton_demo_scene_gamepad_aim_world_target places the right stick aim
// target a fixed distance from the hero along the aim vector.
@(private)
_skeleton_demo_scene_gamepad_aim_world_target :: proc(
	hero: engine.Vec2,
	aim: engine.Vec2,
) -> engine.Vec2 {
	if engine.vec_length_squared(aim) <= 0 {
		return hero
	}
	return hero + engine.vec_normalize(aim) * SKELETON_DEMO_GAMEPAD_AIM_DISTANCE
}

// _skeleton_demo_scene_rig_aim moves a world aim target into skeleton space and
// mirrors x when the draw flips the pose.
@(private)
_skeleton_demo_scene_rig_aim :: proc(
	hero: engine.Vec2,
	facing: f32,
	world_target: engine.Vec2,
) -> engine.Vec2 {
	aim := world_target - hero
	if facing < 0 {
		aim.x = -aim.x
	}
	return aim
}

// _skeleton_demo_scene_move applies one walk step and clamps the hero to the
// stage.
@(private)
_skeleton_demo_scene_move :: proc(
	position: engine.Vec2,
	direction: f32,
	delta_time: f32,
) -> engine.Vec2 {
	moved := position
	moved.x = clamp(
		moved.x + direction * SKELETON_DEMO_MOVE_SPEED * delta_time,
		SKELETON_DEMO_MIN_X,
		SKELETON_DEMO_MAX_X,
	)
	return moved
}

// _skeleton_demo_scene_clip_name returns the rig clip name for a scene clip.
@(private)
_skeleton_demo_scene_clip_name :: proc(clip: Skeleton_Demo_Clip) -> string {
	switch clip {
	case .Idle:
		return SKELETON_DEMO_CLIP_IDLE
	case .Walk:
		return SKELETON_DEMO_CLIP_WALK
	case .Slash:
		return SKELETON_DEMO_CLIP_SLASH
	}
	return SKELETON_DEMO_CLIP_IDLE
}

// _skeleton_demo_scene_bone_index finds a bone by name, or -1 when it is
// missing.
@(private)
_skeleton_demo_scene_bone_index :: proc(skeleton: ^engine.Skeleton, name: string) -> int {
	for bone, index in skeleton.bones {
		if bone.name == name {
			return index
		}
	}
	return -1
}

// _skeleton_demo_scene_aim_target pulls the wrist target back from the mouse by
// the blade length, so the blade tip lands near the cursor.
@(private)
_skeleton_demo_scene_aim_target :: proc(shoulder, mouse: engine.Vec2) -> engine.Vec2 {
	to_mouse := mouse - shoulder
	distance := engine.vec_length(to_mouse)
	if distance <= SKELETON_DEMO_SWORD_REACH {
		return mouse
	}
	return mouse - to_mouse / distance * SKELETON_DEMO_SWORD_REACH
}

// _skeleton_demo_scene_draw_stage draws a backdrop, a floor, and two posts.
@(private)
_skeleton_demo_scene_draw_stage :: proc() {
	engine.shapes_draw_rectangle(engine.Rect{-420, -260, 840, 470}, engine.COLOR_DARK_BLUE)
	engine.shapes_draw_rectangle_outline(engine.Rect{-420, -260, 840, 470}, 2, engine.COLOR_BLUE)
	engine.shapes_draw_rectangle(
		engine.Rect{-520, SKELETON_DEMO_FLOOR_Y - 6, 1040, 18},
		engine.COLOR_DARK_GRAY,
	)
	engine.shapes_draw_line(
		{-520, SKELETON_DEMO_FLOOR_Y},
		{520, SKELETON_DEMO_FLOOR_Y},
		3,
		engine.COLOR_GRAY,
	)
	for post_x in ([2]f32{-360, 360}) {
		engine.shapes_draw_rectangle(
			engine.Rect{post_x - 8, -260, 16, 470},
			engine.COLOR_DARK_GRAY,
		)
		engine.shapes_draw_circle({post_x, -250}, 10, engine.COLOR_LIGHT_YELLOW)
	}
}

// _skeleton_demo_scene_draw_shadow draws a soft mark under the hero.
@(private)
_skeleton_demo_scene_draw_shadow :: proc(hero_x: f32) {
	engine.shapes_draw_ellipse(
		{hero_x, SKELETON_DEMO_FLOOR_Y - 2},
		{34, 7},
		engine.COLOR_DARK_GRAY,
	)
}

// _skeleton_demo_scene_draw_fallback animates simple shapes when the rig or the
// atlas is missing.
@(private)
_skeleton_demo_scene_draw_fallback :: proc(scene: ^Skeleton_Demo_Scene_Data) {
	base := engine.Vec2{scene.hero_position.x, SKELETON_DEMO_FLOOR_Y - 36}
	swing := math.sin(scene.clock * 2 * math.PI) * 0.7
	leg_swing := f32(0)
	if scene.current_clip == .Walk {
		leg_swing = math.sin(scene.clock * 2 * math.PI / 0.6) * 0.5
	} else if scene.current_clip == .Slash {
		swing = -2.2 + (1 - scene.slash_timer / SKELETON_DEMO_SLASH_DURATION) * 2.8
	}

	body := engine.rect_from_center_size(base, {44, 72})
	engine.shapes_draw_rectangle(body, engine.COLOR_LIGHT_BLUE)
	engine.shapes_draw_rectangle_outline(body, 2, engine.COLOR_DARK_BLUE)
	engine.shapes_draw_circle({base.x, base.y - 54}, 16, engine.COLOR_LIGHT_GRAY)
	engine.shapes_draw_circle_outline({base.x, base.y - 54}, 16, 2, engine.COLOR_DARK_GRAY)

	leg_start := engine.Vec2{base.x - 10, base.y + 30}
	engine.shapes_draw_line(
		leg_start,
		leg_start + engine.vec_rotate({0, 34}, leg_swing),
		8,
		engine.COLOR_DARK_BLUE,
	)
	engine.shapes_draw_line(
		leg_start + {20, 0},
		leg_start + {20, 0} + engine.vec_rotate({0, 34}, -leg_swing),
		8,
		engine.COLOR_DARK_BLUE,
	)

	arm_start := engine.Vec2{base.x + 20, base.y - 24}
	arm_end := arm_start + engine.vec_rotate({0, 44}, swing)
	engine.shapes_draw_line(arm_start, arm_end, 8, engine.COLOR_LIGHT_BLUE)
	engine.shapes_draw_circle(arm_end, 7, engine.COLOR_LIGHT_GRAY)

	sword_end := arm_end + engine.vec_rotate({0, 34}, swing)
	engine.shapes_draw_line(arm_end, sword_end, 5, engine.COLOR_LIGHT_GRAY)
	guard := engine.vec_rotate({8, 0}, swing)
	engine.shapes_draw_line(arm_end - guard, arm_end + guard, 4, engine.COLOR_YELLOW)
}

// _skeleton_demo_scene_draw_hud draws the clip name, hero position, counts, and
// buttons.
@(private)
_skeleton_demo_scene_draw_hud :: proc(
	ctx: ^engine.UI_Context,
	scene: ^Skeleton_Demo_Scene_Data,
	game_data: ^Example_Data,
) {
	rect := engine.ui_anchor_rect(
		engine.ui_screen_size(),
		{420, 300},
		.Top_Left,
		EXAMPLE_PANEL_MARGIN,
	)
	if engine.ui_hud_window(ctx, "Skeleton demo", rect, {.RESPONSIVE}) {
		engine.ui_layout_row(ctx, {-1})
		engine.ui_label(
			ctx,
			fmt.tprintf(
				"Clip %s   Time %.2f s",
				_skeleton_demo_scene_clip_name(scene.current_clip),
				engine.skeleton_time(&scene.skeleton),
			),
		)
		engine.ui_layout_row(ctx, {-1})
		slot_count := engine.skeleton_slot_count(&scene.skeleton)
		switch {
		case slot_count == 0:
			engine.ui_label(ctx, "Fallback: rig missing")
		case !game_data.assets.has_skeleton_atlas:
			engine.ui_label(ctx, "Fallback: atlas missing")
		case:
			engine.ui_label(
				ctx,
				fmt.tprintf(
					"Slots %d   Events %d   X %.0f",
					slot_count,
					scene.event_count,
					scene.hero_position.x,
				),
			)
		}
		engine.ui_layout_row(ctx, {-1})
		engine.ui_label(ctx, "Move: A/D, arrows, or left stick/D-pad. Aim: mouse or right stick.")
		engine.ui_layout_row(ctx, {-1})
		engine.ui_label(ctx, "Slash: Space, J, A, or X. Reset: R or LB.")
		engine.ui_layout_row(ctx, {-1})
		if .SUBMIT in engine.ui_button(ctx, "Slash") {
			_skeleton_demo_scene_slash(scene, game_data)
		}
		engine.ui_layout_row(ctx, {-1})
		if .SUBMIT in engine.ui_button(ctx, "Reset") {
			_skeleton_demo_scene_reset(scene, game_data)
		}
		engine.ui_layout_row(ctx, {-1})
		if .SUBMIT in engine.ui_button(ctx, "Back to launcher") {
			example_play_sfx(game_data, game_data.assets.click, 0.5)
			example_shell_transition_start(game_data, .Launcher)
		}
	}
}
