package engine

// SPRITE_ANIMATION_EVENT_CAPACITY is how many events one update can queue.
SPRITE_ANIMATION_EVENT_CAPACITY :: 8

// Sprite_Animation_State pairs a state id with its animation and settings.
Sprite_Animation_State :: struct($State_Id: typeid) {
	id:        State_Id,
	animation: Texture_Atlas_Animation,
	looping:   bool,
	speed:     f32,
}

// Sprite_Animation_Transition allows a change from one state to another.
Sprite_Animation_Transition :: struct($State_Id: typeid) {
	from: State_Id,
	to:   State_Id,
}

// Sprite_Animation_Event_Kind is the kind of change an event reports.
Sprite_Animation_Event_Kind :: enum {
	Frame_Changed,
	Finished,
	State_Changed,
}

// Sprite_Animation_Event reports a frame or state change. The previous fields
// hold the old values.
Sprite_Animation_Event :: struct($State_Id: typeid) {
	kind:           Sprite_Animation_Event_Kind,
	previous_frame: int,
	frame:          int,
	previous_state: State_Id,
	state:          State_Id,
}

// Sprite_Animation_State_Machine stores states and allowed transitions, and
// plays the current state. The event queue keeps at most
// SPRITE_ANIMATION_EVENT_CAPACITY events.
Sprite_Animation_State_Machine :: struct($State_Id: typeid) {
	states:         []Sprite_Animation_State(State_Id),
	transitions:    []Sprite_Animation_Transition(State_Id),
	current:        State_Id,
	player:         Sprite_Animation_Player,
	events:         [SPRITE_ANIMATION_EVENT_CAPACITY]Sprite_Animation_Event(State_Id),
	event_count:    int,
	dropped_events: int,
}

// sprite_animation_state_machine_init stores the state and transition slices and
// starts in initial_state. The slices must outlive the machine.
sprite_animation_state_machine_init :: proc(
	machine: ^Sprite_Animation_State_Machine($State_Id),
	states: []Sprite_Animation_State(State_Id),
	transitions: []Sprite_Animation_Transition(State_Id),
	initial_state: State_Id,
) {
	machine.states = states
	machine.transitions = transitions
	machine.current = initial_state
	machine.event_count = 0
	machine.dropped_events = 0
	state, found := _sprite_animation_state_machine_find(machine, initial_state)
	if found {
		_sprite_animation_state_machine_play_state(machine, state^)
	}
}

// sprite_animation_state_machine_update advances the player and queues frame and
// finish events. Events stay queued until clear_events.
sprite_animation_state_machine_update :: proc(
	machine: ^Sprite_Animation_State_Machine($State_Id),
	delta_time: f32,
) {
	previous_frame := machine.player.frame
	frame_changed, finished := sprite_animation_player_update(&machine.player, delta_time)
	if frame_changed {
		_sprite_animation_state_machine_push_event(
			machine,
			Sprite_Animation_Event(State_Id) {
				kind = .Frame_Changed,
				previous_frame = previous_frame,
				frame = machine.player.frame,
				previous_state = machine.current,
				state = machine.current,
			},
		)
	}
	if finished {
		_sprite_animation_state_machine_push_event(
			machine,
			Sprite_Animation_Event(State_Id) {
				kind = .Finished,
				previous_frame = previous_frame,
				frame = machine.player.frame,
				previous_state = machine.current,
				state = machine.current,
			},
		)
	}
}

// sprite_animation_state_machine_can_transition returns true when a listed
// transition allows the change. A change to the current state is always
// allowed.
sprite_animation_state_machine_can_transition :: proc(
	machine: ^Sprite_Animation_State_Machine($State_Id),
	to: State_Id,
) -> bool {
	if machine.current == to {
		return true
	}
	for transition in machine.transitions {
		if transition.from == machine.current && transition.to == to {
			return true
		}
	}
	return false
}

// sprite_animation_state_machine_transition changes state when the transition is
// allowed. It returns false for an unknown or disallowed state.
sprite_animation_state_machine_transition :: proc(
	machine: ^Sprite_Animation_State_Machine($State_Id),
	to: State_Id,
) -> bool {
	if machine.current == to {
		return true
	}
	if !sprite_animation_state_machine_can_transition(machine, to) {
		return false
	}
	state, found := _sprite_animation_state_machine_find(machine, to)
	if !found {
		return false
	}

	previous_state := machine.current
	machine.current = to
	_sprite_animation_state_machine_play_state(machine, state^)
	_sprite_animation_state_machine_push_event(
		machine,
		Sprite_Animation_Event(State_Id) {
			kind = .State_Changed,
			previous_state = previous_state,
			state = to,
		},
	)
	return true
}

// sprite_animation_state_machine_current returns the active state id.
sprite_animation_state_machine_current :: proc(
	machine: ^Sprite_Animation_State_Machine($State_Id),
) -> State_Id {
	return machine.current
}

// sprite_animation_state_machine_events returns the queued events. The caller
// clears them with clear_events.
sprite_animation_state_machine_events :: proc(
	machine: ^Sprite_Animation_State_Machine($State_Id),
) -> []Sprite_Animation_Event(State_Id) {
	return machine.events[:machine.event_count]
}

// sprite_animation_state_machine_clear_events empties the event queue and
// resets the dropped count.
sprite_animation_state_machine_clear_events :: proc(
	machine: ^Sprite_Animation_State_Machine($State_Id),
) {
	machine.event_count = 0
	machine.dropped_events = 0
}

// sprite_animation_state_machine_draw draws the current state animation at
// position with rotation in radians.
sprite_animation_state_machine_draw :: proc(
	texture_atlas: Texture_Atlas,
	machine: ^Sprite_Animation_State_Machine($State_Id),
	position: Vec2,
	rotation: f32 = 0,
	tint: Color = COLOR_WHITE,
) {
	sprite_animation_player_draw(texture_atlas, machine.player, position, rotation, tint)
}

@(private)
_sprite_animation_state_machine_find :: proc(
	machine: ^Sprite_Animation_State_Machine($State_Id),
	id: State_Id,
) -> (
	state: ^Sprite_Animation_State(State_Id),
	found: bool,
) {
	for &candidate in machine.states {
		if candidate.id == id {
			return &candidate, true
		}
	}
	return nil, false
}

@(private)
_sprite_animation_state_machine_play_state :: proc(
	machine: ^Sprite_Animation_State_Machine($State_Id),
	state: Sprite_Animation_State(State_Id),
) {
	machine.player = sprite_animation_player_init(state.animation, state.looping ? .Loop : .Once)
	if state.speed > 0 {
		machine.player.speed = state.speed
	}
}

@(private)
_sprite_animation_state_machine_push_event :: proc(
	machine: ^Sprite_Animation_State_Machine($State_Id),
	event: Sprite_Animation_Event(State_Id),
) {
	if machine.event_count >= len(machine.events) {
		machine.dropped_events += 1
		return
	}
	machine.events[machine.event_count] = event
	machine.event_count += 1
}
