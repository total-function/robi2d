#+build !js
package engine

import "core:fmt"
import "core:math"
import "core:mem"
import "core:testing"

@(private)
_SKELETON_TEST_ROOT_BONE :: `{"name":"root","parent":-1,"offset":[0,0],"rotation":0,"scale":[1,1],"length":0}`

@(private)
_SKELETON_TEST_BONES ::
	`{"name":"root","parent":-1,"offset":[0,0],"rotation":0,"scale":[1,1],"length":0},` +
	`{"name":"chest","parent":0,"offset":[0,-20],"rotation":90,"scale":[1,1],"length":18},` +
	`{"name":"arm","parent":1,"offset":[10,0],"rotation":0,"scale":[1,1],"length":24}`

@(private)
_SKELETON_TEST_SLOTS ::
	`{"part":"body","bone":1,"offset":[0,0],"rotation":0,"scale":[1,1],"z":0,"tile":{"source":[2,2,36,48],"origin":[18,24]}},` +
	`{"part":"arm","bone":2,"offset":[0,0],"rotation":0,"scale":[1,1],"z":2,"tile":{"source":[40,2,20,60],"origin":[10,8]}}`

@(private)
_SKELETON_TEST_ANIMATION ::
	`{"name":"wave","duration":1.0,"loop":true,"tracks":[` +
	`{"bone":2,"rotate":[{"time":0,"value":0},{"time":0.5,"value":40},{"time":1,"value":0}]}],` +
	`"events":[{"time":0,"name":"start"},{"time":0.5,"name":"swish"}]}`

@(private)
_SKELETON_TEST_EMPTY_ANIMATION :: `{"name":"wave","duration":1.0,"loop":true,"tracks":[],"events":[]}`

@(private)
_SKELETON_TEST_SCALE_BONES ::
	`{"name":"root","parent":-1,"offset":[0,0],"rotation":0,"scale":[2,2],"length":0},` +
	`{"name":"chest","parent":0,"offset":[10,5],"rotation":30,"scale":[0.5,3],"length":0},` +
	`{"name":"arm","parent":1,"offset":[4,0],"rotation":15,"scale":[1,2],"length":0}`

@(private)
_SKELETON_TEST_NON_LOOP_ANIMATION :: `{"name":"dash","duration":0.5,"loop":false,"tracks":[],"events":[{"time":0,"name":"start"},{"time":0.5,"name":"end"}]}`

@(private)
_Skeleton_Test_Case :: struct {
	label:    string,
	document: string,
}

// _skeleton_test_document builds a compiled rig document from its parts.
@(private)
_skeleton_test_document :: proc(
	bones: string,
	slots: string,
	animations: string,
	version := "1",
) -> string {
	return fmt.tprintf(
		`{{"version": %s, "name": "hero", "atlas": "shared/atlas.png", "bones": [%s], "slots": [%s], "animations": [%s]}}`,
		version,
		bones,
		slots,
		animations,
	)
}

// _skeleton_test_load fails the test when the document does not load. It never
// skips, so a broken loader cannot pass silently.
@(private)
_skeleton_test_load :: proc(t: ^testing.T, document: string) -> Skeleton {
	skeleton, err := skeleton_load_from_bytes(transmute([]byte)document)
	testing.expectf(t, err == .None, "load failed: %s", skeleton_error_string(err))
	return skeleton
}

@(private)
_skeleton_test_expect_near :: proc(
	t: ^testing.T,
	label: string,
	actual: f32,
	expected: f32,
	tolerance: f32 = 1e-5,
) {
	testing.expectf(
		t,
		abs(actual - expected) <= tolerance,
		"%s: got %f, want %f",
		label,
		actual,
		expected,
	)
}

@(private)
_skeleton_test_expect_vec_near :: proc(
	t: ^testing.T,
	label: string,
	actual: Vec2,
	expected: Vec2,
	tolerance: f32 = 1e-5,
) {
	testing.expectf(
		t,
		abs(actual.x - expected.x) <= tolerance && abs(actual.y - expected.y) <= tolerance,
		"%s: got %v, want %v",
		label,
		actual,
		expected,
	)
}

@(private)
_skeleton_test_expect_event :: proc(t: ^testing.T, skeleton: ^Skeleton, name: string, time: f32) {
	event, found := skeleton_poll_event(skeleton)
	testing.expectf(t, found, "expected event %q at %f, got none", name, time)
	if !found {
		return
	}
	testing.expectf(t, event.name == name, "expected event %q, got %q", name, event.name)
	_skeleton_test_expect_near(t, "event time", event.time, time)
}

@(test)
skeleton_load_reads_compiled_fields :: proc(t: ^testing.T) {
	// Given a minimal compiled rig with three bones, two slots, and one clip
	document := _skeleton_test_document(
		_SKELETON_TEST_BONES,
		_SKELETON_TEST_SLOTS,
		_SKELETON_TEST_ANIMATION,
	)

	// When it loads
	skeleton := _skeleton_test_load(t, document)
	defer skeleton_destroy(&skeleton)

	// Then the names, counts, indices, and tile rects survive
	testing.expect_value(t, skeleton.name, "hero")
	testing.expect_value(t, skeleton.atlas, "shared/atlas.png")
	testing.expect_value(t, skeleton_bone_count(&skeleton), 3)
	testing.expect_value(t, skeleton_slot_count(&skeleton), 2)
	testing.expect_value(t, len(skeleton.animations), 1)

	testing.expect_value(t, skeleton.bones[0].name, "root")
	testing.expect_value(t, skeleton.bones[0].parent, -1)
	testing.expect_value(t, skeleton.bones[1].name, "chest")
	testing.expect_value(t, skeleton.bones[1].parent, 0)
	testing.expect_value(t, skeleton.bones[2].name, "arm")
	testing.expect_value(t, skeleton.bones[2].parent, 1)

	testing.expect_value(t, skeleton.slots[0].part, "body")
	testing.expect_value(t, skeleton.slots[0].bone, 1)
	testing.expect_value(t, skeleton.slots[0].z, 0)
	testing.expect_value(t, skeleton.slots[0].tile.source, Rect{2, 2, 36, 48})
	testing.expect_value(t, skeleton.slots[0].tile.origin, Vec2{18, 24})
	testing.expect_value(t, skeleton.slots[1].part, "arm")
	testing.expect_value(t, skeleton.slots[1].bone, 2)
	testing.expect_value(t, skeleton.slots[1].z, 2)
	testing.expect_value(t, skeleton.slots[1].tile.source, Rect{40, 2, 20, 60})
	testing.expect_value(t, skeleton.slots[1].tile.origin, Vec2{10, 8})

	testing.expect_value(t, skeleton.animations[0].name, "wave")
	testing.expect_value(t, skeleton.animations[0].duration, 1.0)
	testing.expect(t, skeleton.animations[0].loop)
	testing.expect_value(t, len(skeleton.animations[0].tracks), 1)
	testing.expect_value(t, skeleton.animations[0].tracks[0].bone, 2)
	testing.expect_value(t, len(skeleton.animations[0].tracks[0].rotate), 3)
	_skeleton_test_expect_near(
		t,
		"track rotation",
		skeleton.animations[0].tracks[0].rotate[1].value,
		40 * math.PI / 180,
	)
	testing.expect_value(t, skeleton.animations[0].events[0].name, "start")
	testing.expect_value(t, skeleton.animations[0].events[1].name, "swish")

	// Then the rig starts with no clip
	testing.expect(t, !skeleton_is_playing(&skeleton))
	testing.expect(t, !skeleton_is_finished(&skeleton))
	testing.expect_value(t, skeleton_time(&skeleton), 0)

	// Then the slots keep the compiled draw order
	testing.expect(t, skeleton.slots[0].z <= skeleton.slots[1].z)
}

@(test)
skeleton_zero_value_is_valid :: proc(t: ^testing.T) {
	// Given a zero skeleton
	skeleton: Skeleton

	// When the public API is used on it
	// Then counts and flags are zero, and calls do nothing
	testing.expect_value(t, skeleton_bone_count(&skeleton), 0)
	testing.expect_value(t, skeleton_slot_count(&skeleton), 0)
	testing.expect(t, !skeleton_is_playing(&skeleton))
	testing.expect(t, !skeleton_is_finished(&skeleton))
	testing.expect_value(t, skeleton_time(&skeleton), 0)

	position, rotation, scale := skeleton_bone_world_transform(&skeleton, 0)
	testing.expect_value(t, position, Vec2{})
	testing.expect_value(t, rotation, 0)
	testing.expect_value(t, scale, Vec2{})

	_, found := skeleton_poll_event(&skeleton)
	testing.expect(t, !found)

	skeleton_update(&skeleton, 1.0)
	skeleton_stop(&skeleton)
	skeleton_draw(&skeleton, {})
	skeleton_destroy(&skeleton)
	skeleton_destroy(&skeleton)
}

@(test)
skeleton_transforms_compose_parent_first :: proc(t: ^testing.T) {
	// Given the minimal rig with a chest turned 90 degrees
	document := _skeleton_test_document(
		_SKELETON_TEST_BONES,
		_SKELETON_TEST_SLOTS,
		_SKELETON_TEST_ANIMATION,
	)
	skeleton := _skeleton_test_load(t, document)
	defer skeleton_destroy(&skeleton)

	// When the world transforms are read
	root_position, root_rotation, root_scale := skeleton_bone_world_transform(&skeleton, 0)
	chest_position, chest_rotation, chest_scale := skeleton_bone_world_transform(&skeleton, 1)
	arm_position, arm_rotation, arm_scale := skeleton_bone_world_transform(&skeleton, 2)

	// Then the root is the identity
	testing.expect_value(t, root_position, Vec2{0, 0})
	testing.expect_value(t, root_rotation, 0)
	testing.expect_value(t, root_scale, Vec2{1, 1})

	// Then the chest sits above the root, and its degrees became radians
	_skeleton_test_expect_vec_near(t, "chest position", chest_position, {0, -20})
	_skeleton_test_expect_near(t, "chest rotation", chest_rotation, math.PI / 2)
	testing.expect_value(t, chest_scale, Vec2{1, 1})

	// Then the arm offset turns with the chest
	_skeleton_test_expect_vec_near(t, "arm position", arm_position, {0, -10})
	_skeleton_test_expect_near(t, "arm rotation", arm_rotation, math.PI / 2)
	testing.expect_value(t, arm_scale, Vec2{1, 1})

	// When the clip reaches its middle rotate key
	testing.expect(t, skeleton_play(&skeleton, "wave"))
	skeleton_update(&skeleton, 0.5)

	// Then the track rotation adds to the chest rotation in radians
	_, animated_rotation, _ := skeleton_bone_world_transform(&skeleton, 2)
	_skeleton_test_expect_near(
		t,
		"animated arm rotation",
		animated_rotation,
		math.PI / 2 + 40 * math.PI / 180,
	)

	// Then an out-of-range index returns a zero transform
	out_position, out_rotation, out_scale := skeleton_bone_world_transform(&skeleton, 99)
	testing.expect_value(t, out_position, Vec2{})
	testing.expect_value(t, out_rotation, 0)
	testing.expect_value(t, out_scale, Vec2{})
}

@(test)
skeleton_transforms_compose_scale :: proc(t: ^testing.T) {
	// Given a rig with non-uniform scale on every bone
	document := _skeleton_test_document(_SKELETON_TEST_SCALE_BONES, "", "")
	skeleton := _skeleton_test_load(t, document)
	defer skeleton_destroy(&skeleton)

	// When the arm world transform is read
	arm_position, arm_rotation, arm_scale := skeleton_bone_world_transform(&skeleton, 2)

	// Then the parent offset is scaled and the arm offset turns with the chest
	expected_position := Vec2 {
		20 + 4 * math.cos_f32(math.PI / 6),
		10 + 4 * math.sin_f32(math.PI / 6),
	}
	_skeleton_test_expect_vec_near(t, "arm position", arm_position, expected_position)
	_skeleton_test_expect_near(t, "arm rotation", arm_rotation, math.PI / 4)
	testing.expect_value(t, arm_scale, Vec2{1, 12})
}

@(test)
skeleton_slot_draw_rect_keeps_pivot_separate :: proc(t: ^testing.T) {
	// Given a slot with a 36 by 48 tile and an 18 by 24 pivot
	slot := Skeleton_Slot {
		tile = {source = Rect{2, 2, 36, 48}, origin = {18, 24}},
	}
	world := _Skeleton_Transform {
		scale = {1, 1},
	}

	// When the draw rectangle is built at {100, 50}
	destination, origin, source, rotation := _skeleton_slot_draw_rect(
		slot,
		world,
		{100, 50},
		false,
	)

	// Then the destination keeps the slot position and the pivot stays separate
	testing.expect_value(t, destination, Rect{100, 50, 36, 48})
	testing.expect_value(t, origin, Vec2{18, 24})
	testing.expect_value(t, source, Rect{2, 2, 36, 48})
	testing.expect_value(t, rotation, f32(0))

	// When the world scale is non-uniform and negative
	world = _Skeleton_Transform {
		scale = {-2, 3},
	}
	destination, origin, source, rotation = _skeleton_slot_draw_rect(slot, world, {0, 0}, false)

	// Then size and pivot use the absolute scale
	testing.expect_value(t, destination, Rect{0, 0, 72, 144})
	testing.expect_value(t, origin, Vec2{36, 72})
	testing.expect_value(t, source, Rect{2, 2, 36, 48})
}

@(test)
skeleton_slot_draw_rect_mirrors_around_position :: proc(t: ^testing.T) {
	// Given a slot at x 40 with a 36 wide tile and a 10 wide pivot
	slot := Skeleton_Slot {
		tile = {source = Rect{2, 2, 36, 48}, origin = {10, 24}},
	}
	world := _Skeleton_Transform {
		position = {40, 10},
		rotation = 0.25,
		scale    = {1, 1},
	}

	// When the draw rectangle is mirrored around the hero at x 100
	destination, origin, source, rotation := _skeleton_slot_draw_rect(slot, world, {100, 0}, true)

	// Then the slot moves to the other side, the pivot flips with the tile, and
	// the rotation takes the opposite turn
	testing.expect_value(t, destination, Rect{60, 10, 36, 48})
	testing.expect_value(t, origin, Vec2{26, 24})
	testing.expect_value(t, source, Rect{2, 2, -36, 48})
	_skeleton_test_expect_near(t, "rotation", rotation, -0.25)
}

@(test)
skeleton_draw_with_zero_texture_is_safe :: proc(t: ^testing.T) {
	// Given a loaded rig
	document := _skeleton_test_document(
		_SKELETON_TEST_BONES,
		_SKELETON_TEST_SLOTS,
		_SKELETON_TEST_ANIMATION,
	)
	skeleton := _skeleton_test_load(t, document)
	defer skeleton_destroy(&skeleton)

	// When it is drawn with a zero texture
	// Then nothing draws and nothing crashes
	skeleton_draw(&skeleton, {})
	skeleton_draw(&skeleton, {}, {10, 20}, COLOR_RED)
}

@(test)
skeleton_play_queues_time_zero_event :: proc(t: ^testing.T) {
	// Given a rig with an event at time 0
	document := _skeleton_test_document(
		_SKELETON_TEST_BONES,
		_SKELETON_TEST_SLOTS,
		_SKELETON_TEST_ANIMATION,
	)
	skeleton := _skeleton_test_load(t, document)
	defer skeleton_destroy(&skeleton)

	// When the clip plays
	playing := skeleton_play(&skeleton, "wave")

	// Then the time-0 event is queued exactly once
	testing.expect(t, playing)
	testing.expect(t, skeleton_is_playing(&skeleton))
	testing.expect(t, !skeleton_is_finished(&skeleton))
	testing.expect_value(t, skeleton_time(&skeleton), 0)
	_skeleton_test_expect_event(t, &skeleton, "start", 0)
	_, found := skeleton_poll_event(&skeleton)
	testing.expect(t, !found)
}

@(test)
skeleton_play_rejects_unknown_name :: proc(t: ^testing.T) {
	// Given a playing clip
	document := _skeleton_test_document(
		_SKELETON_TEST_BONES,
		_SKELETON_TEST_SLOTS,
		_SKELETON_TEST_ANIMATION,
	)
	skeleton := _skeleton_test_load(t, document)
	defer skeleton_destroy(&skeleton)
	testing.expect(t, skeleton_play(&skeleton, "wave"))

	// When an unknown name is played
	playing := skeleton_play(&skeleton, "jump")

	// Then the call fails and the current clip stays selected
	testing.expect(t, !playing)
	testing.expect(t, skeleton_is_playing(&skeleton))
	testing.expect_value(t, skeleton.animations[skeleton.active_animation].name, "wave")
}

@(test)
skeleton_update_ignores_non_positive_delta :: proc(t: ^testing.T) {
	// Given a playing clip
	document := _skeleton_test_document(
		_SKELETON_TEST_BONES,
		_SKELETON_TEST_SLOTS,
		_SKELETON_TEST_ANIMATION,
	)
	skeleton := _skeleton_test_load(t, document)
	defer skeleton_destroy(&skeleton)
	testing.expect(t, skeleton_play(&skeleton, "wave"))
	_skeleton_test_expect_event(t, &skeleton, "start", 0)

	// When the update has a zero or negative delta
	skeleton_update(&skeleton, 0)
	skeleton_update(&skeleton, -1)

	// Then the time and the queue do not change
	testing.expect_value(t, skeleton_time(&skeleton), 0)
	_, found := skeleton_poll_event(&skeleton)
	testing.expect(t, !found)
}

@(test)
skeleton_update_queues_crossed_event :: proc(t: ^testing.T) {
	// Given a playing clip with an event at 0.5 seconds
	document := _skeleton_test_document(
		_SKELETON_TEST_BONES,
		_SKELETON_TEST_SLOTS,
		_SKELETON_TEST_ANIMATION,
	)
	skeleton := _skeleton_test_load(t, document)
	defer skeleton_destroy(&skeleton)
	testing.expect(t, skeleton_play(&skeleton, "wave"))
	_skeleton_test_expect_event(t, &skeleton, "start", 0)

	// When the update stays before the event
	skeleton_update(&skeleton, 0.25)

	// Then nothing is queued
	_, found := skeleton_poll_event(&skeleton)
	testing.expect(t, !found)
	_skeleton_test_expect_near(t, "time before event", skeleton_time(&skeleton), 0.25)

	// When a later update crosses the event
	skeleton_update(&skeleton, 0.30)

	// Then the crossed event is queued once
	_skeleton_test_expect_event(t, &skeleton, "swish", 0.5)
	_, found = skeleton_poll_event(&skeleton)
	testing.expect(t, !found)
}

@(test)
skeleton_loop_restart_queues_time_zero_again :: proc(t: ^testing.T) {
	// Given a playing looping clip
	document := _skeleton_test_document(
		_SKELETON_TEST_BONES,
		_SKELETON_TEST_SLOTS,
		_SKELETON_TEST_ANIMATION,
	)
	skeleton := _skeleton_test_load(t, document)
	defer skeleton_destroy(&skeleton)
	testing.expect(t, skeleton_play(&skeleton, "wave"))
	_skeleton_test_expect_event(t, &skeleton, "start", 0)

	// When the update crosses the mid-clip event
	skeleton_update(&skeleton, 0.6)

	// Then the mid-clip event is queued
	_skeleton_test_expect_event(t, &skeleton, "swish", 0.5)

	// When the update wraps the clip
	skeleton_update(&skeleton, 0.5)

	// Then the next cycle queues its time-0 event and the time wraps
	_skeleton_test_expect_event(t, &skeleton, "start", 0)
	_skeleton_test_expect_near(t, "wrapped time", skeleton_time(&skeleton), 0.1)
	_, found := skeleton_poll_event(&skeleton)
	testing.expect(t, !found)

	// When the wrapped cycle crosses the mid-clip event
	skeleton_update(&skeleton, 0.4)

	// Then that event is queued again
	_skeleton_test_expect_event(t, &skeleton, "swish", 0.5)
}

@(test)
skeleton_non_loop_finishes_at_duration :: proc(t: ^testing.T) {
	// Given a non-loop clip with an event at its end
	document := _skeleton_test_document(
		_SKELETON_TEST_BONES,
		_SKELETON_TEST_SLOTS,
		_SKELETON_TEST_NON_LOOP_ANIMATION,
	)
	skeleton := _skeleton_test_load(t, document)
	defer skeleton_destroy(&skeleton)
	testing.expect(t, skeleton_play(&skeleton, "dash"))
	_skeleton_test_expect_event(t, &skeleton, "start", 0)

	// When an update passes the duration
	skeleton_update(&skeleton, 1.0)

	// Then the clip stops at the duration, sets finished, and queues the end event
	testing.expect(t, !skeleton_is_playing(&skeleton))
	testing.expect(t, skeleton_is_finished(&skeleton))
	_skeleton_test_expect_near(t, "finished time", skeleton_time(&skeleton), 0.5)
	_skeleton_test_expect_event(t, &skeleton, "end", 0.5)

	// When the stopped clip is updated again
	skeleton_update(&skeleton, 1.0)

	// Then the time and the queue do not change
	_skeleton_test_expect_near(t, "stopped time", skeleton_time(&skeleton), 0.5)
	_, found := skeleton_poll_event(&skeleton)
	testing.expect(t, !found)
}

@(test)
skeleton_stop_clears_events_and_resets_time :: proc(t: ^testing.T) {
	// Given a playing clip with queued and crossed events
	document := _skeleton_test_document(
		_SKELETON_TEST_BONES,
		_SKELETON_TEST_SLOTS,
		_SKELETON_TEST_ANIMATION,
	)
	skeleton := _skeleton_test_load(t, document)
	defer skeleton_destroy(&skeleton)
	testing.expect(t, skeleton_play(&skeleton, "wave"))
	skeleton_update(&skeleton, 0.6)

	// When the clip stops
	skeleton_stop(&skeleton)

	// Then it is stopped, rewound, and the queue is empty
	testing.expect(t, !skeleton_is_playing(&skeleton))
	testing.expect(t, !skeleton_is_finished(&skeleton))
	testing.expect_value(t, skeleton_time(&skeleton), 0)
	_, found := skeleton_poll_event(&skeleton)
	testing.expect(t, !found)
}

@(test)
skeleton_update_caps_huge_delta_events :: proc(t: ^testing.T) {
	// Given a playing looping clip with two events per cycle
	document := _skeleton_test_document(
		_SKELETON_TEST_BONES,
		_SKELETON_TEST_SLOTS,
		_SKELETON_TEST_ANIMATION,
	)
	skeleton := _skeleton_test_load(t, document)
	defer skeleton_destroy(&skeleton)
	testing.expect(t, skeleton_play(&skeleton, "wave"))
	_skeleton_test_expect_event(t, &skeleton, "start", 0)

	// When one update crosses 1000 cycles and lands partway through a cycle
	skeleton_update(&skeleton, 1000.25)

	// Then the queue holds exactly the events of 64 cycles: the tail of the
	// first cycle, then 63 full cycles with one time-0 and one mid-clip event.
	event_count := 0
	for {
		_, found := skeleton_poll_event(&skeleton)
		if !found {
			break
		}
		event_count += 1
	}
	testing.expect_value(t, event_count, 2 * SKELETON_MAX_LOOP_EVENTS - 1)

	// Then the time is set with the modulo, not advanced by the whole delta
	_skeleton_test_expect_near(t, "capped time", skeleton_time(&skeleton), 0.25)
}

@(test)
skeleton_load_rejects_bad_documents :: proc(t: ^testing.T) {
	// Given a set of documents that each break one rule
	valid_bones := _SKELETON_TEST_ROOT_BONE
	valid_animation := _SKELETON_TEST_EMPTY_ANIMATION
	unsorted_track := `{"name":"wave","duration":1.0,"loop":true,"tracks":[{"bone":0,"rotate":[{"time":0.5,"value":10},{"time":0.2,"value":20}]}],"events":[]}`
	duplicate_time_track := `{"name":"wave","duration":1.0,"loop":true,"tracks":[{"bone":0,"rotate":[{"time":0.5,"value":10},{"time":0.5,"value":20}]}],"events":[]}`
	out_of_range_track := `{"name":"wave","duration":1.0,"loop":true,"tracks":[{"bone":0,"rotate":[{"time":0,"value":0},{"time":2.0,"value":10}]}],"events":[]}`
	late_event_animation := `{"name":"wave","duration":1.0,"loop":true,"tracks":[],"events":[{"time":2.0,"name":"late"}]}`
	repeated_event_animation := `{"name":"wave","duration":1.0,"loop":true,"tracks":[],"events":[{"time":0.5,"name":"swish"},{"time":0.5,"name":"swish"}]}`
	empty_track_animation := `{"name":"wave","duration":1.0,"loop":true,"tracks":[{"bone":0}],"events":[]}`
	cycle_bones :=
		`{"name":"root","parent":1,"offset":[0,0],"rotation":0,"scale":[1,1],"length":0},` +
		`{"name":"chest","parent":0,"offset":[0,0],"rotation":0,"scale":[1,1],"length":0}`
	bad_parent_bone := `{"name":"root","parent":5,"offset":[0,0],"rotation":0,"scale":[1,1],"length":0}`
	missing_length_bone := `{"name":"root","parent":-1,"offset":[0,0],"rotation":0,"scale":[1,1]}`
	bad_tile_position_slots := `{"part":"body","bone":0,"offset":[0,0],"rotation":0,"scale":[1,1],"z":0,"tile":{"source":[-1,2,20,20],"origin":[10,10]}}`
	bad_tile_size_slots := `{"part":"body","bone":0,"offset":[0,0],"rotation":0,"scale":[1,1],"z":0,"tile":{"source":[2,2,0,20],"origin":[10,10]}}`
	missing_loop_animation := `{"name":"wave","duration":1.0,"tracks":[],"events":[]}`

	cases := []_Skeleton_Test_Case {
		{"invalid JSON", `{"version":`},
		{"wrong version", _skeleton_test_document(valid_bones, "", valid_animation, "2")},
		{"wrong version type", _skeleton_test_document(valid_bones, "", valid_animation, `"1"`)},
		{
			"missing name",
			fmt.tprintf(
				`{{"version": 1, "atlas": "shared/atlas.png", "bones": [%s], "slots": [], "animations": [%s]}}`,
				valid_bones,
				valid_animation,
			),
		},
		{
			"unknown field",
			fmt.tprintf(
				`{{"version": 1, "name": "hero", "atlas": "shared/atlas.png", "extra": 1, "bones": [%s], "slots": [], "animations": [%s]}}`,
				valid_bones,
				valid_animation,
			),
		},
		{"bad parent index", _skeleton_test_document(bad_parent_bone, "", valid_animation)},
		{"parent cycle", _skeleton_test_document(cycle_bones, "", valid_animation)},
		{
			"duplicate bone",
			_skeleton_test_document(
				fmt.tprintf("%s,%s", valid_bones, valid_bones),
				"",
				valid_animation,
			),
		},
		{
			"duplicate animation",
			_skeleton_test_document(
				valid_bones,
				"",
				fmt.tprintf("%s,%s", valid_animation, valid_animation),
			),
		},
		{"key outside range", _skeleton_test_document(valid_bones, "", out_of_range_track)},
		{"unsorted key time", _skeleton_test_document(valid_bones, "", unsorted_track)},
		{"duplicate key time", _skeleton_test_document(valid_bones, "", duplicate_time_track)},
		{"event outside range", _skeleton_test_document(valid_bones, "", late_event_animation)},
		{
			"repeated event pair",
			_skeleton_test_document(valid_bones, "", repeated_event_animation),
		},
		{"track with no keys", _skeleton_test_document(valid_bones, "", empty_track_animation)},
		{
			"zero duration",
			_skeleton_test_document(
				valid_bones,
				"",
				`{"name":"wave","duration":0,"loop":true,"tracks":[],"events":[]}`,
			),
		},
		{
			"negative duration",
			_skeleton_test_document(
				valid_bones,
				"",
				`{"name":"wave","duration":-1,"loop":true,"tracks":[],"events":[]}`,
			),
		},
		{"bad tile position", _skeleton_test_document(valid_bones, bad_tile_position_slots, "")},
		{"bad tile size", _skeleton_test_document(valid_bones, bad_tile_size_slots, "")},
		{"missing bone field", _skeleton_test_document(missing_length_bone, "", valid_animation)},
		{
			"missing animation field",
			_skeleton_test_document(valid_bones, "", missing_loop_animation),
		},
	}

	for test_case in cases {
		// When the document loads with a tracking allocator
		tracker: mem.Tracking_Allocator
		mem.tracking_allocator_init(&tracker, context.allocator)
		tracker.bad_free_callback = mem.tracking_allocator_bad_free_callback_add_to_array
		skeleton, err := skeleton_load_from_bytes(
			transmute([]byte)test_case.document,
			mem.tracking_allocator(&tracker),
		)

		// Then the load fails with a zero skeleton and no allocation left
		testing.expectf(
			t,
			err != .None,
			"%s: expected an error, got %s",
			test_case.label,
			skeleton_error_string(err),
		)
		if err == .None {
			skeleton_destroy(&skeleton)
		}
		testing.expectf(
			t,
			skeleton_bone_count(&skeleton) == 0,
			"%s: expected a zero skeleton",
			test_case.label,
		)
		testing.expectf(
			t,
			len(tracker.allocation_map) == 0,
			"%s: leaked %d allocation(s)",
			test_case.label,
			len(tracker.allocation_map),
		)
		testing.expectf(
			t,
			len(tracker.bad_free_array) == 0,
			"%s: had %d bad free(s)",
			test_case.label,
			len(tracker.bad_free_array),
		)
		mem.tracking_allocator_destroy(&tracker)
	}
}

@(test)
skeleton_destroy_releases_allocations :: proc(t: ^testing.T) {
	// Given a rig loaded with a tracking allocator
	document := _skeleton_test_document(
		_SKELETON_TEST_BONES,
		_SKELETON_TEST_SLOTS,
		_SKELETON_TEST_ANIMATION,
	)
	tracker: mem.Tracking_Allocator
	mem.tracking_allocator_init(&tracker, context.allocator)
	tracker.bad_free_callback = mem.tracking_allocator_bad_free_callback_add_to_array
	defer mem.tracking_allocator_destroy(&tracker)

	skeleton, err := skeleton_load_from_bytes(
		transmute([]byte)document,
		mem.tracking_allocator(&tracker),
	)
	testing.expectf(t, err == .None, "load failed: %s", skeleton_error_string(err))
	testing.expect(t, len(tracker.allocation_map) > 0)

	// When it is destroyed twice
	skeleton_destroy(&skeleton)
	skeleton_destroy(&skeleton)

	// Then every allocation is freed and the second destroy is a no-op
	testing.expectf(
		t,
		len(tracker.allocation_map) == 0,
		"leaked %d allocation(s)",
		len(tracker.allocation_map),
	)
	testing.expectf(
		t,
		len(tracker.bad_free_array) == 0,
		"had %d bad free(s)",
		len(tracker.bad_free_array),
	)
}
