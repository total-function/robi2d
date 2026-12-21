package engine

//==============================================================================
// PUBLIC NAVIGATION API
//==============================================================================

// ui_nav_focus selects the widget with `id` for keyboard and gamepad
// navigation. It sets the visible navigation focus and clears pending actions
// for the previous widget. Mouse movement hides focus without clearing `nav_id`;
// the next navigation key shows it again at that widget. The widget claims the
// focus when it draws this frame.
ui_nav_focus :: proc(ctx: ^UI_Context, id: UI_Id) {
	ctx.nav_id = id
	ctx.nav_active = id != 0
	ctx.nav_claimed = false
	ctx.nav_confirm_pressed = false
	ctx.nav_adjust_pressed = 0
	_ui_nav_reset_repeat(ctx)
}

// ui_nav_clear removes keyboard and gamepad navigation focus, including a
// remembered hidden selection, and clears any pending navigation action.
ui_nav_clear :: proc(ctx: ^UI_Context) {
	ctx.nav_id = 0
	ctx.nav_active = false
	ctx.nav_claimed = false
	ctx.nav_confirm_pressed = false
	ctx.nav_adjust_pressed = 0
	_ui_nav_reset_repeat(ctx)
}

// ui_nav_is_active reports whether keyboard or gamepad navigation currently
// shows a focused widget. Mouse movement hides the focus ring but keeps `nav_id`
// remembered, so this returns false until a navigation key shows focus again.
ui_nav_is_active :: proc(ctx: ^UI_Context) -> bool {
	return ctx.nav_id != 0 && ctx.nav_active
}

// ui_nav_back_pressed reports whether back or cancel was pressed this frame in
// a UI scope, including a remembered hidden navigation selection, and no
// textbox or popup consumed it. A UI scope is a focused or remembered navigation
// widget (even when mouse movement hid its focus ring), an open modal, a text
// edit, or a popup that back closed. Game code reads it after `ui_begin` to
// close a panel or a modal. With no UI scope, back is left to game input
// actions.
ui_nav_back_pressed :: proc(ctx: ^UI_Context) -> bool {
	return ctx.nav_back_pressed && !ctx.nav_back_handled
}

//==============================================================================
// STATE HELPERS
//==============================================================================

@(private)
_ui_nav_reset_repeat :: proc(ctx: ^UI_Context) {
	ctx.nav_repeat_dx = 0
	ctx.nav_repeat_dy = 0
	ctx.nav_repeat_timer = 0
}

@(private)
_ui_nav_begin_frame :: proc(ctx: ^UI_Context) {
	previous_count := min(ctx.nav_item_count, i32(UI_NAV_ITEM_CAPACITY))
	for index in 0 ..< int(previous_count) {
		ctx.nav_previous_items[index] = ctx.nav_items[index]
	}
	ctx.nav_previous_count = previous_count
	ctx.nav_item_count = 0
	ctx.nav_claimed = false
	ctx.nav_focused_index = -1
	ctx.nav_confirm_pressed = false
	ctx.nav_adjust_pressed = 0
	ctx.nav_back_pressed = false
	ctx.nav_back_handled = false
	ctx.nav_edit_cancelled = false
	ctx.textbox_entered_id = 0
}

@(private)
_ui_nav_clear_focus :: proc(ctx: ^UI_Context) {
	ctx.nav_id = 0
	ctx.nav_active = false
	ctx.nav_claimed = false
	ctx.nav_focused_index = -1
	_ui_nav_reset_repeat(ctx)
}

@(private)
_ui_nav_is_text_editing :: proc(ctx: ^UI_Context) -> bool {
	return ctx.focus_id != 0 && ctx.textbox_state.id == u64(ctx.focus_id)
}

@(private)
_ui_is_text_editing :: proc(ctx: ^UI_Context) -> bool {
	return _ui_nav_is_text_editing(ctx)
}

@(private)
_ui_nav_root_available :: proc(root: ^UI_Container) -> bool {
	if root == nil {
		return false
	}
	if root.head == nil {
		// A test or custom frame can draw without a root jump command.
		return true
	}
	return bool(root.open)
}

//==============================================================================
// WIDGET REGISTRATION AND ACTION HELPERS
//==============================================================================

@(private)
_ui_nav_register :: proc(
	ctx: ^UI_Context,
	id: UI_Id,
	rect: UI_Rect,
	kind: UI_Widget_Kind,
	options: UI_Options,
) {
	if id == 0 || .NO_NAV in options || .NO_INTERACT in options {
		return
	}
	root := _ui_current_root_container(ctx)
	if root == nil {
		return
	}
	container := ctx.container_stack.idx > 0 ? _ui_get_current_container(ctx) : nil
	for existing_index in 0 ..< int(ctx.nav_item_count) {
		if ctx.nav_items[existing_index].id == id {
			item := &ctx.nav_items[existing_index]
			item.rect = rect
			item.kind = kind
			item.root = root
			item.container = container
			item.default_focus = .DEFAULT_FOCUS in options
			if ctx.nav_id == id {
				ctx.nav_claimed = true
				ctx.nav_focused_index = i32(existing_index)
			}
			return
		}
	}
	if ctx.nav_item_count >= UI_NAV_ITEM_CAPACITY {
		ctx.dropped_nav_items += 1
		return
	}
	index := ctx.nav_item_count
	ctx.nav_items[index] = UI_Nav_Item {
		id            = id,
		rect          = rect,
		kind          = kind,
		root          = root,
		container     = container,
		default_focus = .DEFAULT_FOCUS in options,
	}
	ctx.nav_item_count += 1
	if ctx.nav_id == id {
		ctx.nav_claimed = true
		ctx.nav_focused_index = index
	}
}

@(private)
_ui_nav_is_focused :: proc(ctx: ^UI_Context, id: UI_Id) -> bool {
	return id != 0 && ctx.nav_id == id && ctx.nav_active
}

@(private)
_ui_nav_can_act :: proc(ctx: ^UI_Context) -> bool {
	if ctx.disabled_depth > 0 {
		return false
	}
	if ctx.modal_active {
		if _ui_current_root_container(ctx) != ctx.modal_container {
			return false
		}
	}
	return true
}

@(private)
_ui_nav_confirm :: proc(ctx: ^UI_Context, id: UI_Id) -> bool {
	if !_ui_nav_is_focused(ctx, id) || !_ui_nav_can_act(ctx) {
		return false
	}
	if !ctx.nav_confirm_pressed {
		return false
	}
	ctx.nav_confirm_pressed = false
	return true
}

@(private)
_ui_nav_take_adjust :: proc(ctx: ^UI_Context, id: UI_Id) -> i32 {
	if !_ui_nav_is_focused(ctx, id) || !_ui_nav_can_act(ctx) {
		return 0
	}
	if ctx.nav_adjust_pressed == 0 {
		return 0
	}
	adjust := ctx.nav_adjust_pressed
	ctx.nav_adjust_pressed = 0
	return adjust
}

//==============================================================================
// GAMEPAD HELPERS
//==============================================================================

@(private)
_ui_nav_gamepad_button_went_down :: proc(
	input_manager: ^Input_Manager,
	button: Gamepad_Button,
) -> bool {
	if _gamepad_backend.button_went_down == nil && !_engine_initialized {
		return false
	}
	for pad in 0 ..< GAMEPAD_MAX_COUNT {
		if gamepad_button_went_down(input_manager, .UI, pad, button) {
			return true
		}
	}
	return false
}

@(private)
_ui_nav_gamepad_button_held :: proc(
	input_manager: ^Input_Manager,
	button: Gamepad_Button,
) -> bool {
	if _gamepad_backend.button_is_held == nil && !_engine_initialized {
		return false
	}
	for pad in 0 ..< GAMEPAD_MAX_COUNT {
		if gamepad_button_is_held(input_manager, .UI, pad, button) {
			return true
		}
	}
	return false
}

@(private)
_ui_nav_gamepad_axis :: proc(input_manager: ^Input_Manager, axis: Gamepad_Axis) -> f32 {
	if _gamepad_backend.get_axis == nil && !_engine_initialized {
		return 0
	}
	for pad in 0 ..< GAMEPAD_MAX_COUNT {
		value := gamepad_get_axis(input_manager, .UI, pad, axis, UI_NAV_STICK_DEADZONE)
		if value != 0 {
			return value
		}
	}
	return 0
}

@(private)
_ui_nav_gamepad_stick_direction :: proc(input_manager: ^Input_Manager) -> (i32, i32) {
	x := _ui_nav_gamepad_axis(input_manager, .Left_Stick_X)
	y := _ui_nav_gamepad_axis(input_manager, .Left_Stick_Y)
	if x == 0 && y == 0 {
		return 0, 0
	}
	if abs(x) >= abs(y) {
		return x > 0 ? 1 : -1, 0
	}
	return 0, y > 0 ? 1 : -1
}

@(private)
_ui_nav_gamepad_held_direction :: proc(input_manager: ^Input_Manager) -> (i32, i32) {
	dx, dy: i32
	if _ui_nav_gamepad_button_held(input_manager, .Left_Face_Left) {dx -= 1}
	if _ui_nav_gamepad_button_held(input_manager, .Left_Face_Right) {dx += 1}
	if _ui_nav_gamepad_button_held(input_manager, .Left_Face_Up) {dy -= 1}
	if _ui_nav_gamepad_button_held(input_manager, .Left_Face_Down) {dy += 1}
	if dx != 0 || dy != 0 {
		return dx > 0 ? 1 : (dx < 0 ? -1 : 0), dy > 0 ? 1 : (dy < 0 ? -1 : 0)
	}
	return _ui_nav_gamepad_stick_direction(input_manager)
}

@(private)
_ui_nav_gamepad_edge_direction :: proc(input_manager: ^Input_Manager) -> (i32, i32) {
	dx, dy: i32
	if _ui_nav_gamepad_button_went_down(input_manager, .Left_Face_Left) {dx -= 1}
	if _ui_nav_gamepad_button_went_down(input_manager, .Left_Face_Right) {dx += 1}
	if _ui_nav_gamepad_button_went_down(input_manager, .Left_Face_Up) {dy -= 1}
	if _ui_nav_gamepad_button_went_down(input_manager, .Left_Face_Down) {dy += 1}
	return dx, dy
}

//==============================================================================
// INPUT PROCESSING
//==============================================================================

@(private)
_ui_nav_normalize_direction :: proc(dx, dy: i32) -> (i32, i32) {
	x := clamp(dx, -1, 1)
	y := clamp(dy, -1, 1)
	if x != 0 {
		return x, 0
	}
	return 0, y
}

@(private)
_ui_nav_keyboard_edge_direction :: proc(ctx: ^UI_Context) -> (i32, i32) {
	dx, dy: i32
	if .LEFT in ctx.key_pressed_bits {dx -= 1}
	if .RIGHT in ctx.key_pressed_bits {dx += 1}
	if .UP in ctx.key_pressed_bits {dy -= 1}
	if .DOWN in ctx.key_pressed_bits {dy += 1}
	return _ui_nav_normalize_direction(dx, dy)
}

@(private)
_ui_nav_keyboard_held_direction :: proc(ctx: ^UI_Context) -> (i32, i32) {
	dx, dy: i32
	if .LEFT in ctx.key_down_bits {dx -= 1}
	if .RIGHT in ctx.key_down_bits {dx += 1}
	if .UP in ctx.key_down_bits {dy -= 1}
	if .DOWN in ctx.key_down_bits {dy += 1}
	return _ui_nav_normalize_direction(dx, dy)
}

@(private)
_ui_nav_find_previous :: proc(ctx: ^UI_Context, id: UI_Id) -> (item: ^UI_Nav_Item, found: bool) {
	if id == 0 {
		return nil, false
	}
	for index in 0 ..< int(ctx.nav_previous_count) {
		candidate := &ctx.nav_previous_items[index]
		if candidate.id == id {
			return candidate, true
		}
	}
	return nil, false
}

@(private)
_ui_nav_scope_root :: proc(ctx: ^UI_Context) -> ^UI_Container {
	if ctx.modal_active &&
	   ctx.modal_container != nil &&
	   _ui_nav_root_available(ctx.modal_container) {
		return ctx.modal_container
	}
	if ctx.nav_id != 0 {
		if item, found := _ui_nav_find_previous(ctx, ctx.nav_id);
		   found && _ui_nav_root_available(item.root) {
			return item.root
		}
	}
	best: ^UI_Container
	best_zindex: i32
	has_best := false
	for index in 0 ..< int(ctx.nav_previous_count) {
		item := &ctx.nav_previous_items[index]
		if !_ui_nav_root_available(item.root) {
			continue
		}
		if !has_best || item.root.zindex > best_zindex {
			best = item.root
			best_zindex = item.root.zindex
			has_best = true
		}
	}
	return has_best ? best : nil
}

@(private)
_ui_nav_kind_adjusts :: proc(kind: UI_Widget_Kind) -> bool {
	#partial switch kind {
	case .Slider, .Number, .Toggle:
		return true
	}
	return false
}

@(private)
_ui_nav_ranges_overlap :: proc(a_start, a_len, b_start, b_len: i32) -> bool {
	return a_start < b_start + b_len && b_start < a_start + a_len
}

@(private)
_ui_nav_find_directional :: proc(
	ctx: ^UI_Context,
	current: ^UI_Nav_Item,
	scope: ^UI_Container,
	dx, dy: i32,
) -> (
	item: ^UI_Nav_Item,
	found: bool,
) {
	current_cx := current.rect.x + current.rect.w / 2
	current_cy := current.rect.y + current.rect.h / 2

	best_overlap: ^UI_Nav_Item
	best_overlap_score := i32(0x3fff_ffff)
	best_other: ^UI_Nav_Item
	best_other_score := i32(0x3fff_ffff)

	for index in 0 ..< int(ctx.nav_previous_count) {
		candidate := &ctx.nav_previous_items[index]
		if candidate.root != scope || candidate.id == current.id {
			continue
		}
		cand_cx := candidate.rect.x + candidate.rect.w / 2
		cand_cy := candidate.rect.y + candidate.rect.h / 2
		primary: i32
		cross: i32
		overlap: bool
		if dx != 0 {
			primary = dx > 0 ? cand_cx - current_cx : current_cx - cand_cx
			if primary <= 0 {
				continue
			}
			cross = abs(cand_cy - current_cy)
			overlap = _ui_nav_ranges_overlap(
				current.rect.y,
				current.rect.h,
				candidate.rect.y,
				candidate.rect.h,
			)
		} else {
			primary = dy > 0 ? cand_cy - current_cy : current_cy - cand_cy
			if primary <= 0 {
				continue
			}
			cross = abs(cand_cx - current_cx)
			overlap = _ui_nav_ranges_overlap(
				current.rect.x,
				current.rect.w,
				candidate.rect.x,
				candidate.rect.w,
			)
		}
		if overlap {
			score := primary * 2 + cross
			if score < best_overlap_score {
				best_overlap = candidate
				best_overlap_score = score
			}
		} else {
			score := primary + cross * 2
			if score < best_other_score {
				best_other = candidate
				best_other_score = score
			}
		}
	}
	if best_overlap != nil {
		return best_overlap, true
	}
	if best_other != nil {
		return best_other, true
	}
	return nil, false
}

@(private)
_ui_nav_apply_direction :: proc(ctx: ^UI_Context, dx, dy: i32) -> bool {
	if ctx.nav_id == 0 {
		return false
	}
	scope := _ui_nav_scope_root(ctx)
	if scope == nil {
		// A remembered selection can outlive the previous frame's widget list,
		// for example right after a modal stops drawing over a background panel.
		ctx.nav_active = true
		return true
	}
	current, found := _ui_nav_find_previous(ctx, ctx.nav_id)
	if !found || current.root != scope {
		ctx.nav_active = true
		return true
	}
	ctx.nav_active = true
	if dx != 0 && dy == 0 && _ui_nav_kind_adjusts(current.kind) {
		ctx.nav_adjust_pressed += dx
		ctx.nav_active = true
		return true
	}
	if target, target_found := _ui_nav_find_directional(ctx, current, scope, dx, dy);
	   target_found {
		ctx.nav_id = target.id
		ctx.nav_active = true
		ctx.nav_confirm_pressed = false
		ctx.nav_adjust_pressed = 0
	}
	return true
}

@(private)
_ui_nav_apply_linear :: proc(ctx: ^UI_Context, step: i32) -> bool {
	if ctx.nav_id == 0 {
		return false
	}
	scope := _ui_nav_scope_root(ctx)
	if scope == nil {
		ctx.nav_active = true
		return true
	}
	count := i32(0)
	current_index := i32(-1)
	for index in 0 ..< int(ctx.nav_previous_count) {
		item := &ctx.nav_previous_items[index]
		if item.root != scope {
			continue
		}
		if item.id == ctx.nav_id {
			current_index = count
		}
		count += 1
	}
	if count == 0 || current_index < 0 {
		ctx.nav_active = true
		return true
	}
	target_index := (current_index + step) % count
	if target_index < 0 {
		target_index += count
	}
	walk := i32(0)
	for index in 0 ..< int(ctx.nav_previous_count) {
		item := &ctx.nav_previous_items[index]
		if item.root != scope {
			continue
		}
		if walk == target_index {
			ctx.nav_id = item.id
			ctx.nav_active = true
			ctx.nav_confirm_pressed = false
			ctx.nav_adjust_pressed = 0
			return true
		}
		walk += 1
	}
	return false
}

@(private)
_ui_nav_has_current :: proc(ctx: ^UI_Context) -> bool {
	if ctx.nav_id == 0 {
		return false
	}
	scope := _ui_nav_scope_root(ctx)
	if scope == nil {
		return false
	}
	item, found := _ui_nav_find_previous(ctx, ctx.nav_id)
	return found && item.root == scope
}

@(private)
_ui_nav_close_active_popup :: proc(ctx: ^UI_Context) -> bool {
	if ctx.modal_active && ctx.modal_container != nil {
		return false
	}
	popup: ^UI_Container
	for index in 0 ..< int(ctx.root_list.idx) {
		container := ctx.root_list.items[index]
		if container == nil || !container.is_popup || !bool(container.open) {
			continue
		}
		if popup == nil || container.zindex > popup.zindex {
			popup = container
		}
	}
	if popup == nil {
		return false
	}
	popup.open = false
	focus_in_popup := false
	if item, found := _ui_nav_find_previous(ctx, ctx.nav_id); found && item.root == popup {
		focus_in_popup = true
	}
	if focus_in_popup {
		if popup.nav_return_id != 0 {
			ctx.nav_id = popup.nav_return_id
		} else {
			_ui_nav_clear_focus(ctx)
		}
	}
	popup.nav_return_id = 0
	_ui_nav_reset_repeat(ctx)
	return true
}

@(private)
_UI_Nav_Input_Options :: struct {
	delta_time:       f32,
	shift_held:       bool,
	mouse_took_over:  bool,
	window_unfocused: bool,
}

@(private)
_ui_nav_held_direction :: proc(
	ctx: ^UI_Context,
	input_manager: ^Input_Manager,
) -> (
	dx: i32,
	dy: i32,
) {
	dx, dy = _ui_nav_keyboard_held_direction(ctx)
	if dx == 0 && dy == 0 {
		dx, dy = _ui_nav_gamepad_held_direction(input_manager)
	}
	return dx, dy
}

@(private)
_ui_nav_process_input :: proc(
	ctx: ^UI_Context,
	input_manager: ^Input_Manager,
	options: _UI_Nav_Input_Options,
) -> bool {
	if options.window_unfocused {
		ui_nav_clear(ctx)
		ctx.nav_back_pressed = false
		ctx.nav_back_handled = false
		return false
	}
	if options.mouse_took_over {
		// Keep nav_id as the remembered selection so Back still finds the open
		// panel and the next navigation key can show focus again. Remember the
		// direction that is already held, so it does not reactivate focus.
		ctx.nav_active = false
		ctx.nav_claimed = false
		ctx.nav_confirm_pressed = false
		ctx.nav_adjust_pressed = 0
		held_dx, held_dy := _ui_nav_held_direction(ctx, input_manager)
		ctx.nav_repeat_dx = held_dx
		ctx.nav_repeat_dy = held_dy
		ctx.nav_repeat_timer = UI_NAV_REPEAT_DELAY
	}

	back_pressed :=
		.ESCAPE in ctx.key_pressed_bits ||
		_ui_nav_gamepad_button_went_down(input_manager, .Right_Face_Right)
	if back_pressed {
		if _ui_nav_is_text_editing(ctx) {
			ctx.nav_back_pressed = true
			ctx.nav_back_handled = true
			ctx.nav_edit_cancelled = true
			ctx.nav_confirm_pressed = false
			ctx.nav_adjust_pressed = 0
			_ui_nav_reset_repeat(ctx)
			_ui_set_focus(ctx, 0)
			return true
		}
		if _ui_nav_close_active_popup(ctx) {
			ctx.nav_back_pressed = true
			ctx.nav_back_handled = true
			return true
		}
		if ctx.modal_active || ctx.nav_active || (ctx.nav_id != 0 && _ui_nav_has_current(ctx)) {
			ctx.nav_back_pressed = true
			ctx.nav_back_handled = false
			ctx.nav_confirm_pressed = false
			ctx.nav_adjust_pressed = 0
			_ui_nav_reset_repeat(ctx)
			return true
		}
		return false
	}

	text_editing := _ui_nav_is_text_editing(ctx)
	if text_editing {
		if _ui_nav_gamepad_button_went_down(input_manager, .Right_Face_Down) {
			ctx.key_pressed_bits += {.RETURN}
			return true
		}
		return false
	}

	confirm_edge :=
		.RETURN in ctx.key_pressed_bits ||
		.SPACE in ctx.key_pressed_bits ||
		_ui_nav_gamepad_button_went_down(input_manager, .Right_Face_Down)
	linear_step: i32
	if .TAB in ctx.key_pressed_bits {
		linear_step = options.shift_held ? -1 : 1
	} else if _ui_nav_gamepad_button_went_down(input_manager, .Right_Shoulder) {
		linear_step = 1
	} else if _ui_nav_gamepad_button_went_down(input_manager, .Left_Shoulder) {
		linear_step = -1
	}

	edge_dx, edge_dy := _ui_nav_keyboard_edge_direction(ctx)
	pad_dx, pad_dy := _ui_nav_gamepad_edge_direction(input_manager)
	if pad_dx != 0 || pad_dy != 0 {
		combined_x, combined_y := _ui_nav_normalize_direction(edge_dx + pad_dx, edge_dy + pad_dy)
		edge_dx, edge_dy = combined_x, combined_y
	}

	held_dx, held_dy := _ui_nav_held_direction(ctx, input_manager)

	has_direction := false
	dir_dx, dir_dy: i32
	if edge_dx != 0 || edge_dy != 0 {
		has_direction = true
		dir_dx, dir_dy = edge_dx, edge_dy
		ctx.nav_repeat_dx = held_dx != 0 || held_dy != 0 ? held_dx : edge_dx
		ctx.nav_repeat_dy = held_dx != 0 || held_dy != 0 ? held_dy : edge_dy
		ctx.nav_repeat_timer = UI_NAV_REPEAT_DELAY
	} else if held_dx != 0 || held_dy != 0 {
		direction_changed := held_dx != ctx.nav_repeat_dx || held_dy != ctx.nav_repeat_dy
		if !ctx.nav_active {
			// A direction that was already held when the mouse hid focus stays
			// ignored. A fresh direction change shows focus again.
			if direction_changed {
				has_direction = true
				dir_dx, dir_dy = held_dx, held_dy
				ctx.nav_repeat_dx = held_dx
				ctx.nav_repeat_dy = held_dy
				ctx.nav_repeat_timer = UI_NAV_REPEAT_DELAY
			}
		} else if direction_changed {
			has_direction = true
			dir_dx, dir_dy = held_dx, held_dy
			ctx.nav_repeat_dx = held_dx
			ctx.nav_repeat_dy = held_dy
			ctx.nav_repeat_timer = UI_NAV_REPEAT_DELAY
		} else {
			ctx.nav_repeat_timer -= options.delta_time
			if ctx.nav_repeat_timer <= 0 {
				has_direction = true
				dir_dx, dir_dy = held_dx, held_dy
				ctx.nav_repeat_timer = UI_NAV_REPEAT_RATE
			}
		}
	} else {
		_ui_nav_reset_repeat(ctx)
	}

	if confirm_edge && _ui_nav_has_current(ctx) {
		ctx.nav_confirm_pressed = true
		ctx.nav_active = true
		return true
	}
	if linear_step != 0 && _ui_nav_apply_linear(ctx, linear_step) {
		return true
	}
	if has_direction && _ui_nav_apply_direction(ctx, dir_dx, dir_dy) {
		return true
	}
	return false
}

//==============================================================================
// END OF FRAME
//==============================================================================

@(private)
_ui_nav_scroll_container_into_view :: proc(
	ctx: ^UI_Context,
	container: ^UI_Container,
	rect: UI_Rect,
) {
	if container.no_scroll || container.body.w <= 0 || container.body.h <= 0 {
		return
	}
	padding := ctx.style.padding
	visible := _ui_expand_rect(container.body, -padding)
	if visible.w <= 0 || visible.h <= 0 {
		return
	}
	max_scroll_x := max(container.content_size.x + padding * 2 - container.body.w, 0)
	max_scroll_y := max(container.content_size.y + padding * 2 - container.body.h, 0)
	scroll_x := container.scroll.x
	scroll_y := container.scroll.y
	if rect.x < visible.x {
		scroll_x -= visible.x - rect.x
	}
	if rect.x + rect.w > visible.x + visible.w {
		scroll_x += rect.x + rect.w - (visible.x + visible.w)
	}
	if rect.y < visible.y {
		scroll_y -= visible.y - rect.y
	}
	if rect.y + rect.h > visible.y + visible.h {
		scroll_y += rect.y + rect.h - (visible.y + visible.h)
	}
	container.scroll.x = clamp(scroll_x, 0, max_scroll_x)
	container.scroll.y = clamp(scroll_y, 0, max_scroll_y)
}

@(private)
_ui_nav_scroll_item_into_view :: proc(ctx: ^UI_Context, item: ^UI_Nav_Item) {
	container := item.container
	for container != nil {
		_ui_nav_scroll_container_into_view(ctx, container, item.rect)
		container = container.parent
	}
}

@(private)
_ui_nav_find_current_item :: proc(
	ctx: ^UI_Context,
	id: UI_Id,
) -> (
	item: ^UI_Nav_Item,
	found: bool,
) {
	if id == 0 {
		return nil, false
	}
	for index in 0 ..< int(ctx.nav_item_count) {
		if ctx.nav_items[index].id == id {
			return &ctx.nav_items[index], true
		}
	}
	return nil, false
}

@(private)
_ui_nav_root_is_drawn :: proc(ctx: ^UI_Context, root: ^UI_Container) -> bool {
	if root == nil {
		return false
	}
	for index in 0 ..< int(ctx.root_list.idx) {
		if ctx.root_list.items[index] == root {
			return true
		}
	}
	return false
}

@(private)
_ui_nav_focus_root :: proc(ctx: ^UI_Context) -> ^UI_Container {
	if ctx.nav_id == 0 {
		return nil
	}
	if item, found := _ui_nav_find_previous(ctx, ctx.nav_id); found {
		return item.root
	}
	if item, found := _ui_nav_find_current_item(ctx, ctx.nav_id); found {
		return item.root
	}
	return nil
}

@(private)
_ui_nav_find_current_index :: proc(ctx: ^UI_Context, id: UI_Id) -> i32 {
	if id == 0 {
		return -1
	}
	for index in 0 ..< int(ctx.nav_item_count) {
		if ctx.nav_items[index].id == id {
			return i32(index)
		}
	}
	return -1
}

@(private)
_ui_nav_end_frame :: proc(ctx: ^UI_Context, modal_closed_this_frame: bool) {
	// Restore or clear focus when the selected widget's popup closed.
	if ctx.nav_id != 0 &&
	   ctx.nav_claimed &&
	   ctx.nav_focused_index >= 0 &&
	   ctx.nav_focused_index < ctx.nav_item_count {
		item := &ctx.nav_items[ctx.nav_focused_index]
		if item.root != nil && item.root.head != nil && !bool(item.root.open) {
			root := item.root
			restored := root.nav_return_id != 0
			if restored {
				ctx.nav_id = root.nav_return_id
				ctx.nav_claimed = true
				ctx.nav_focused_index = _ui_nav_find_current_index(ctx, ctx.nav_id)
				root.nav_return_id = 0
				_ui_nav_reset_repeat(ctx)
			} else {
				root.nav_return_id = 0
				_ui_nav_clear_focus(ctx)
			}
		}
	}

	if ctx.nav_id != 0 && !ctx.nav_claimed {
		restored := false
		if previous, found := _ui_nav_find_previous(ctx, ctx.nav_id);
		   found && previous.root != nil {
			root := previous.root
			root_closed := !_ui_nav_root_is_drawn(ctx, root) || !bool(root.open)
			if root_closed && root.nav_return_id != 0 {
				restore_id := root.nav_return_id
				root.nav_return_id = 0
				ctx.nav_id = restore_id
				ctx.nav_claimed = true
				ctx.nav_focused_index = _ui_nav_find_current_index(ctx, restore_id)
				_ui_nav_reset_repeat(ctx)
				restored = true
			}
		}
		if !restored {
			_ui_nav_clear_focus(ctx)
		}
	}

	// New windows claim focus when they have DEFAULT_FOCUS, are popups or
	// modals, or open while another root owns navigation focus.
	for index in 0 ..< int(ctx.root_list.idx) {
		container := ctx.root_list.items[index]
		if container == nil || !container.nav_initial_pending {
			continue
		}
		active_before := ctx.nav_active && ctx.nav_id != 0
		chosen_id: UI_Id
		first_id: UI_Id
		chosen_index := i32(-1)
		first_index := i32(-1)
		for item_index in 0 ..< int(ctx.nav_item_count) {
			item := &ctx.nav_items[item_index]
			if item.root != container {
				continue
			}
			if first_id == 0 {
				first_id = item.id
				first_index = i32(item_index)
			}
			if item.default_focus && chosen_id == 0 {
				chosen_id = item.id
				chosen_index = i32(item_index)
			}
		}
		// Widgets in this window could not register while a modal from last
		// frame still blocked input. Keep the pending flag so its initial focus
		// applies on the next frame.
		if first_id == 0 && modal_closed_this_frame {
			continue
		}
		container.nav_initial_pending = false
		if chosen_id == 0 && container.nav_initial_required {
			chosen_id = first_id
			chosen_index = first_index
		}
		if chosen_id == 0 && active_before && ctx.nav_id != 0 {
			previous_root := _ui_nav_focus_root(ctx)
			if previous_root != container {
				chosen_id = first_id
				chosen_index = first_index
			}
		}
		if chosen_id != 0 {
			previous_root := _ui_nav_focus_root(ctx)
			if ctx.nav_id != 0 &&
			   ctx.nav_id != chosen_id &&
			   previous_root != nil &&
			   previous_root != container {
				container.nav_return_id = ctx.nav_id
			}
			ctx.nav_id = chosen_id
			ctx.nav_active = true
			ctx.nav_claimed = true
			ctx.nav_focused_index = chosen_index
			ctx.nav_confirm_pressed = false
			ctx.nav_adjust_pressed = 0
			_ui_nav_reset_repeat(ctx)
		}
	}

	if ctx.nav_active && ctx.nav_focused_index >= 0 && ctx.nav_focused_index < ctx.nav_item_count {
		item := &ctx.nav_items[ctx.nav_focused_index]
		if item.id == ctx.nav_id {
			_ui_nav_scroll_item_into_view(ctx, item)
		}
	}
	ctx.nav_confirm_pressed = false
	ctx.nav_adjust_pressed = 0
}
