package tests_integration

import "core:testing"

import under_test "../../engine"
import k2 "../../vendor/karl2d"

@(test)
touch_event_and_touches_reach_the_engine :: proc(t: ^testing.T) {
	// Given a frame with one touch that went down
	setup_fake_k2(1, {0, 0})
	append(&fake_state.events, k2.Event_Touch_Went_Down{id = 7, position = {10, 20}})
	append(&fake_state.touches, k2.Touch{id = 7, position = {10, 20}, went_down = true})
	defer delete(fake_state.events)
	// karl2d keeps touches in an inline fixed-capacity array, so the reset frees
	// nothing. It still restores the fake state for the next test.
	defer fake_state.touches = {}

	// When the engine reads the frame
	events := under_test.event_get_events()
	touches := under_test.touch_get_all()

	// Then the touch event and the touch value both arrive
	testing.expect_value(t, len(events), 1)
	testing.expect_value(t, len(touches), 1)

	#partial switch touch_event in events[0] {
	case under_test.Event_Touch_Went_Down:
		testing.expect_value(t, touch_event.id, k2.Touch_Id(7))
		testing.expect_value(t, touch_event.position, k2.Vec2{10, 20})
	case:
		testing.expect(t, false, "expected a touch down event")
	}

	testing.expect_value(t, touches[0].id, k2.Touch_Id(7))
	testing.expect_value(t, touches[0].position, k2.Vec2{10, 20})
	testing.expect_value(t, touches[0].went_down, true)
}

@(test)
touch_positions_are_logical_on_a_scaled_window :: proc(t: ^testing.T) {
	// Given a scale-2 window with one physical touch
	setup_fake_k2(2, {0, 0})
	append(
		&fake_state.touches,
		k2.Touch{id = 3, position = {200, 100}, delta = {4, 6}, went_down = true},
	)
	defer fake_state.touches = {}

	// When the engine reads the touches
	touches := under_test.touch_get_all()

	// Then the position and delta are logical pixels
	testing.expect_value(t, len(touches), 1)
	testing.expect_value(t, touches[0].position, k2.Vec2{100, 50})
	testing.expect_value(t, touches[0].delta, k2.Vec2{2, 3})
}

@(test)
touch_mouse_emulation_switch_reaches_karl2d :: proc(t: ^testing.T) {
	// Given a frame with touch-to-mouse emulation off
	setup_fake_k2(1, {0, 0})
	under_test.touch_set_mouse_emulation(.None)
	defer under_test.touch_set_mouse_emulation(.None)

	// When the game turns emulation on
	under_test.touch_set_mouse_emulation(.Touch_To_Mouse)

	// Then karl2d stores the new setting
	testing.expect_value(
		t,
		fake_state.mouse_touch_emulation,
		k2.Mouse_Touch_Emulation.Touch_To_Mouse,
	)
}
