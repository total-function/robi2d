package game_test

import "../../engine"
import "core:fmt"

DEBUG_OVERLAY_RECT :: engine.UI_Rect{10, 10, 380, 440}
DEBUG_OVERLAY_EVENT_LIMIT :: 8

@(private)
debug_overlay_visible: bool
@(private)
debug_overlay_pick_enabled: bool
@(private)
debug_overlay_pinned_id: engine.UI_Id
@(private)
debug_overlay_pinned_kind: engine.UI_Widget_Kind
@(private)
debug_overlay_pinned_rect: engine.UI_Rect

// F12 toggles the overlay. It runs in the game loop, so it works in every
// scene, even when a scene has no UI of its own.
debug_overlay_toggle_on_key :: proc(game_state: ^engine.Game_State) {
	for event in game_state.input_manager.events {
		#partial switch event_variant in event {
		case engine.Event_Key_Went_Down:
			if event_variant.key == engine.Keyboard_Key.F12 {
				debug_overlay_visible = !debug_overlay_visible
			}
		}
	}
}

// Draws the overlay last, after the scene's own UI.
debug_overlay_draw :: proc(game_state: ^engine.Game_State) {
	if !debug_overlay_visible {return}
	ctx := &game_state.ui.ctx

	// Read the inspected widget before the overlay draws its own widgets, so
	// the record still describes the scene UI under the mouse.
	inspected_id := ctx.inspect_id
	inspected_kind := ctx.inspect_kind
	inspected_rect := ctx.inspect_rect

	if engine.ui_hud_window(ctx, "Debug", DEBUG_OVERLAY_RECT, {.AUTO_SIZE}) {
		debug_overlay_draw_stats(game_state)
		debug_overlay_draw_events(game_state)
		debug_overlay_draw_inspector(ctx, inspected_id, inspected_kind, inspected_rect)
	}
}

@(private)
debug_overlay_draw_stats :: proc(game_state: ^engine.Game_State) {
	ctx := &game_state.ui.ctx
	fps: f32 = 0
	if game_state.delta_time > 0 {
		fps = 1 / game_state.delta_time
	}
	draw_label_size_to_text(
		ctx,
		fmt.tprintf("fps: %.0f (%.2f ms)", fps, game_state.delta_time * 1000),
	)
	draw_label_size_to_text(
		ctx,
		fmt.tprintf(
			"camera: %.0f zoom x%.2f rot %.2f",
			game_state.camera.target,
			game_state.camera.zoom,
			game_state.camera.rotation,
		),
	)
	draw_label_size_to_text(
		ctx,
		fmt.tprintf("mouse screen: %.0f", game_state.mouse_screen_position),
	)
	draw_label_size_to_text(ctx, fmt.tprintf("mouse world: %.0f", game_state.mouse_world_position))
	draw_label_size_to_text(
		ctx,
		fmt.tprintf(
			"screen: %.0f logical / %.0f physical",
			engine.screen_get_size(),
			engine.screen_get_physical_size(),
		),
	)
	draw_label_size_to_text(ctx, fmt.tprintf("ui drops: %d", ctx.last_dropped_commands))
}

@(private)
debug_overlay_draw_events :: proc(game_state: ^engine.Game_State) {
	ctx := &game_state.ui.ctx
	engine.ui_separator_text(ctx, "Events")

	events := game_state.input_manager.events
	if len(events) == 0 {
		draw_label_size_to_text(ctx, "none")
	}
	for event in events[:min(len(events), DEBUG_OVERLAY_EVENT_LIMIT)] {
		draw_label_size_to_text(ctx, fmt.tprintf("%v", event))
	}

	engine.ui_separator_text(ctx, "Input layers")
	for layer in engine.Input_Layer {
		blocked := !engine.input_is_layer_active(game_state.input_manager, layer)
		draw_label_size_to_text(ctx, fmt.tprintf("%v: %s", layer, blocked ? "blocked" : "active"))
	}
}

@(private)
debug_overlay_draw_inspector :: proc(
	ctx: ^engine.UI_Context,
	inspected_id: engine.UI_Id,
	inspected_kind: engine.UI_Widget_Kind,
	inspected_rect: engine.UI_Rect,
) {
	engine.ui_separator_text(ctx, "Inspector")

	// Read the toggle before drawing it, so turning picking on does not pin the
	// checkbox from the same click.
	pick_enabled := debug_overlay_pick_enabled
	engine.ui_layout_row(ctx, {-1})
	engine.ui_checkbox(ctx, "Pick on click", &debug_overlay_pick_enabled)

	engine.ui_layout_row(ctx, {-1})
	if .SUBMIT in engine.ui_button(ctx, "Clear pin") {
		debug_overlay_pinned_id = 0
	}

	if pick_enabled && engine.UI_Mouse.LEFT in ctx.mouse_pressed_bits && inspected_id != 0 {
		debug_overlay_pinned_id = inspected_id
		debug_overlay_pinned_kind = inspected_kind
		debug_overlay_pinned_rect = inspected_rect
	}

	if debug_overlay_pinned_id == 0 {
		draw_label_size_to_text(ctx, "turn on pick, then click a widget")
		return
	}

	state := "idle"
	if ctx.hover_id == debug_overlay_pinned_id {
		state = "hovered"
	}
	if ctx.focus_id == debug_overlay_pinned_id {
		state = "focused"
	}
	draw_label_size_to_text(ctx, fmt.tprintf("id: %v", debug_overlay_pinned_id))
	draw_label_size_to_text(ctx, fmt.tprintf("kind: %v", debug_overlay_pinned_kind))
	draw_label_size_to_text(
		ctx,
		fmt.tprintf(
			"rect: %d,%d %dx%d",
			debug_overlay_pinned_rect.x,
			debug_overlay_pinned_rect.y,
			debug_overlay_pinned_rect.w,
			debug_overlay_pinned_rect.h,
		),
	)
	draw_label_size_to_text(ctx, fmt.tprintf("state: %s", state))
}
