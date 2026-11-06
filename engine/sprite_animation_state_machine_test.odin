#+build !js
package engine

import "core:testing"

Sprite_Animation_Test_State :: enum {
	Idle,
	Walk,
	Attack,
}

@(private)
_sprite_animation_state_test_init :: proc(
	machine: ^Sprite_Animation_State_Machine(Sprite_Animation_Test_State),
	states: ^[3]Sprite_Animation_State(Sprite_Animation_Test_State),
	transitions: ^[5]Sprite_Animation_Transition(Sprite_Animation_Test_State),
) {
	animation := _sprite_animation_test_animation()
	states^ = {
		{id = .Idle, animation = animation, looping = true, speed = 1},
		{id = .Walk, animation = animation, looping = true, speed = 1},
		{id = .Attack, animation = animation, looping = false, speed = 1},
	}
	transitions^ = {
		{from = .Idle, to = .Walk},
		{from = .Walk, to = .Idle},
		{from = .Idle, to = .Attack},
		{from = .Walk, to = .Attack},
		{from = .Attack, to = .Idle},
	}
	sprite_animation_state_machine_init(machine, states[:], transitions[:], .Idle)
}

@(test)
sprite_animation_state_machine_starts_in_the_initial_state :: proc(t: ^testing.T) {
	// Given
	machine: Sprite_Animation_State_Machine(Sprite_Animation_Test_State)
	states: [3]Sprite_Animation_State(Sprite_Animation_Test_State)
	transitions: [5]Sprite_Animation_Transition(Sprite_Animation_Test_State)

	// When
	_sprite_animation_state_test_init(&machine, &states, &transitions)

	// Then
	testing.expect_value(t, machine.current, Sprite_Animation_Test_State.Idle)
	testing.expect_value(t, machine.player.playing, true)
	testing.expect_value(t, len(machine.states), 3)
}

@(test)
sprite_animation_state_machine_takes_an_allowed_transition :: proc(t: ^testing.T) {
	// Given
	machine: Sprite_Animation_State_Machine(Sprite_Animation_Test_State)
	states: [3]Sprite_Animation_State(Sprite_Animation_Test_State)
	transitions: [5]Sprite_Animation_Transition(Sprite_Animation_Test_State)
	_sprite_animation_state_test_init(&machine, &states, &transitions)

	// When
	taken := sprite_animation_state_machine_transition(&machine, .Walk)

	// Then
	testing.expect_value(t, taken, true)
	testing.expect_value(t, machine.current, Sprite_Animation_Test_State.Walk)
	testing.expect_value(t, machine.player.frame, 0)
	events := sprite_animation_state_machine_events(&machine)
	testing.expect_value(t, len(events), 1)
	testing.expect_value(t, events[0].kind, Sprite_Animation_Event_Kind.State_Changed)
	testing.expect_value(t, events[0].previous_state, Sprite_Animation_Test_State.Idle)
	testing.expect_value(t, events[0].state, Sprite_Animation_Test_State.Walk)
}

@(test)
sprite_animation_state_machine_rejects_a_missing_transition :: proc(t: ^testing.T) {
	// Given
	machine: Sprite_Animation_State_Machine(Sprite_Animation_Test_State)
	states: [3]Sprite_Animation_State(Sprite_Animation_Test_State)
	transitions: [5]Sprite_Animation_Transition(Sprite_Animation_Test_State)
	_sprite_animation_state_test_init(&machine, &states, &transitions)
	sprite_animation_state_machine_transition(&machine, .Attack)
	sprite_animation_state_machine_clear_events(&machine)

	// When
	taken := sprite_animation_state_machine_transition(&machine, .Walk)

	// Then
	testing.expect_value(t, taken, false)
	testing.expect_value(t, machine.current, Sprite_Animation_Test_State.Attack)
	testing.expect_value(t, len(sprite_animation_state_machine_events(&machine)), 0)
}

@(test)
sprite_animation_state_machine_keeps_the_current_state_without_an_event :: proc(t: ^testing.T) {
	// Given
	machine: Sprite_Animation_State_Machine(Sprite_Animation_Test_State)
	states: [3]Sprite_Animation_State(Sprite_Animation_Test_State)
	transitions: [5]Sprite_Animation_Transition(Sprite_Animation_Test_State)
	_sprite_animation_state_test_init(&machine, &states, &transitions)

	// When
	taken := sprite_animation_state_machine_transition(&machine, .Idle)

	// Then
	testing.expect_value(t, taken, true)
	testing.expect_value(t, machine.current, Sprite_Animation_Test_State.Idle)
	testing.expect_value(t, len(sprite_animation_state_machine_events(&machine)), 0)
}

@(test)
sprite_animation_state_machine_follows_a_transition_sequence :: proc(t: ^testing.T) {
	// Given
	machine: Sprite_Animation_State_Machine(Sprite_Animation_Test_State)
	states: [3]Sprite_Animation_State(Sprite_Animation_Test_State)
	transitions: [5]Sprite_Animation_Transition(Sprite_Animation_Test_State)
	_sprite_animation_state_test_init(&machine, &states, &transitions)

	// When
	walk_taken := sprite_animation_state_machine_transition(&machine, .Walk)
	attack_taken := sprite_animation_state_machine_transition(&machine, .Attack)
	sprite_animation_state_machine_clear_events(&machine)
	sprite_animation_state_machine_update(&machine, 0.25)
	finished := false
	for event in sprite_animation_state_machine_events(&machine) {
		if event.kind == .Finished {
			finished = true
		}
	}
	idle_taken := sprite_animation_state_machine_transition(&machine, .Idle)

	// Then
	testing.expect_value(t, walk_taken, true)
	testing.expect_value(t, attack_taken, true)
	testing.expect_value(t, finished, true)
	testing.expect_value(t, idle_taken, true)
	testing.expect_value(t, machine.current, Sprite_Animation_Test_State.Idle)
}

@(test)
sprite_animation_state_machine_reports_frame_changes :: proc(t: ^testing.T) {
	// Given
	machine: Sprite_Animation_State_Machine(Sprite_Animation_Test_State)
	states: [3]Sprite_Animation_State(Sprite_Animation_Test_State)
	transitions: [5]Sprite_Animation_Transition(Sprite_Animation_Test_State)
	_sprite_animation_state_test_init(&machine, &states, &transitions)

	// When
	sprite_animation_state_machine_update(&machine, 0.1)

	// Then
	events := sprite_animation_state_machine_events(&machine)
	testing.expect_value(t, len(events), 1)
	testing.expect_value(t, events[0].kind, Sprite_Animation_Event_Kind.Frame_Changed)
	testing.expect_value(t, events[0].previous_frame, 0)
	testing.expect_value(t, events[0].frame, 1)
}

@(test)
sprite_animation_state_machine_reports_finished :: proc(t: ^testing.T) {
	// Given
	machine: Sprite_Animation_State_Machine(Sprite_Animation_Test_State)
	states: [3]Sprite_Animation_State(Sprite_Animation_Test_State)
	transitions: [5]Sprite_Animation_Transition(Sprite_Animation_Test_State)
	_sprite_animation_state_test_init(&machine, &states, &transitions)
	sprite_animation_state_machine_transition(&machine, .Attack)
	sprite_animation_state_machine_clear_events(&machine)

	// When
	sprite_animation_state_machine_update(&machine, 0.25)

	// Then
	events := sprite_animation_state_machine_events(&machine)
	testing.expect_value(t, len(events), 2)
	testing.expect_value(t, events[1].kind, Sprite_Animation_Event_Kind.Finished)
}

@(test)
sprite_animation_state_machine_drops_events_over_capacity :: proc(t: ^testing.T) {
	// Given
	machine: Sprite_Animation_State_Machine(Sprite_Animation_Test_State)
	states: [3]Sprite_Animation_State(Sprite_Animation_Test_State)
	transitions: [5]Sprite_Animation_Transition(Sprite_Animation_Test_State)
	_sprite_animation_state_test_init(&machine, &states, &transitions)

	// When
	for _ in 0 ..< SPRITE_ANIMATION_EVENT_CAPACITY + 1 {
		sprite_animation_state_machine_update(&machine, 0.1)
	}

	// Then
	testing.expect_value(t, machine.event_count, SPRITE_ANIMATION_EVENT_CAPACITY)
	testing.expect_value(t, machine.dropped_events, 1)
}

@(test)
sprite_animation_state_machine_clear_events_resets_drops :: proc(t: ^testing.T) {
	// Given
	machine: Sprite_Animation_State_Machine(Sprite_Animation_Test_State)
	states: [3]Sprite_Animation_State(Sprite_Animation_Test_State)
	transitions: [5]Sprite_Animation_Transition(Sprite_Animation_Test_State)
	_sprite_animation_state_test_init(&machine, &states, &transitions)
	for _ in 0 ..< SPRITE_ANIMATION_EVENT_CAPACITY + 1 {
		sprite_animation_state_machine_update(&machine, 0.1)
	}

	// When
	sprite_animation_state_machine_clear_events(&machine)

	// Then
	testing.expect_value(t, machine.event_count, 0)
	testing.expect_value(t, machine.dropped_events, 0)
}
