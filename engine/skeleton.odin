package engine

import "base:runtime"
import "core:encoding/json"
import "core:math"
import "core:strings"

// SKELETON_SCHEMA_VERSION is the only compiled rig version this runtime loads.
SKELETON_SCHEMA_VERSION :: 1

// SKELETON_MAX_LOOP_EVENTS is the most loop cycles one skeleton_update queues
// events for. A larger delta sets the time with a modulo and drops the events of
// the extra cycles, so a long frame cannot fill memory.
SKELETON_MAX_LOOP_EVENTS :: 64

@(private)
_SKELETON_NO_ANIMATION :: -1

// Skeleton_Error names why skeleton_load_from_bytes rejected a document. The
// zero value means success.
Skeleton_Error :: enum {
	None,
	Invalid_JSON,
	Missing_Field,
	Invalid_Field,
	Unsupported_Version,
	Duplicate_Name,
	Allocation_Failed,
}

// skeleton_error_string returns a short English description of err.
skeleton_error_string :: proc(err: Skeleton_Error) -> string {
	switch err {
	case .None:
		return "no error"
	case .Invalid_JSON:
		return "document is not valid JSON"
	case .Missing_Field:
		return "document is missing a required field"
	case .Invalid_Field:
		return "document has an invalid field"
	case .Unsupported_Version:
		return "document uses an unsupported rig version"
	case .Duplicate_Name:
		return "document repeats a bone or animation name"
	case .Allocation_Failed:
		return "memory allocation failed"
	}
	return "unknown skeleton error"
}

// Skeleton_Bone is one bone with its local transform.
Skeleton_Bone :: struct {
	// name is the source bone name. The runtime keeps it for diagnostics.
	name:     string,
	// parent is the parent bone index, or -1 for a root bone.
	parent:   int,
	// offset is the local translation in world pixels.
	offset:   Vec2,
	// rotation is the local rotation in radians. The compiled JSON stores degrees.
	rotation: f32,
	// scale is the local scale factor.
	scale:    Vec2,
	// length is the bone length in pixels. The runtime does not draw bones.
	// skeleton_ik_two_bone uses it as the second segment length.
	length:   f32,
}

// Skeleton_Tile is the atlas region that a slot draws.
Skeleton_Tile :: struct {
	// source is the atlas pixel rectangle.
	source: Rect,
	// origin is the draw offset in pixels, measured from the source top-left.
	// It is also the rotation point.
	origin: Vec2,
}

// Skeleton_Slot binds one art part to a bone and one atlas tile.
Skeleton_Slot :: struct {
	// part is the art part name from the compiled rig.
	part:     string,
	// bone is the bone index that moves this slot.
	bone:     int,
	// offset is the local translation in world pixels.
	offset:   Vec2,
	// rotation is the local rotation in radians.
	rotation: f32,
	// scale is the local scale factor.
	scale:    Vec2,
	// z is the compiled draw order key. Slots are stored in draw order.
	z:        int,
	// tile is the atlas rectangle to draw.
	tile:     Skeleton_Tile,
}

// Skeleton_Rotate_Key is one rotation key. time is in seconds and value is in
// radians.
Skeleton_Rotate_Key :: struct {
	time:  f32,
	value: f32,
}

// Skeleton_Vec2_Key is one translate or scale key. time is in seconds and value
// is in world pixels for translate and a factor for scale.
Skeleton_Vec2_Key :: struct {
	time:  f32,
	value: Vec2,
}

// Skeleton_Track animates one bone. A channel with no keys leaves that channel
// at the bone base value.
Skeleton_Track :: struct {
	// bone is the bone index this track drives.
	bone:      int,
	// rotate adds to the base rotation.
	rotate:    []Skeleton_Rotate_Key,
	// translate adds to the base offset.
	translate: []Skeleton_Vec2_Key,
	// scale multiplies the base scale componentwise.
	scale:     []Skeleton_Vec2_Key,
}

// Skeleton_Event_Key is one named event in an animation. time is in seconds.
Skeleton_Event_Key :: struct {
	time: f32,
	name: string,
}

// Skeleton_Animation is one named clip. duration is in seconds and greater than
// zero.
Skeleton_Animation :: struct {
	name:     string,
	duration: f32,
	loop:     bool,
	tracks:   []Skeleton_Track,
	events:   []Skeleton_Event_Key,
}

// Skeleton_Event is one queued animation event. name points at a string owned by
// the skeleton, so it stays valid until skeleton_destroy.
Skeleton_Event :: struct {
	name: string,
	// time is the event time within the clip, in seconds.
	time: f32,
}

@(private)
_Skeleton_Transform :: struct {
	position: Vec2,
	rotation: f32,
	scale:    Vec2,
}

// Skeleton is a loaded compiled rig plus one active clip. Load one with
// skeleton_load_from_bytes and free it with skeleton_destroy. The zero value is
// valid and draws nothing.
Skeleton :: struct {
	// name is the rig name from the compiled file.
	name:             string,
	// atlas is the atlas image path from the compiled file. The runtime does not load it.
	atlas:            string,
	// bones is stored in compiled order.
	bones:            []Skeleton_Bone,
	// slots is stored in draw order: ascending z, then source order.
	slots:            []Skeleton_Slot,
	// animations is stored in compiled order. skeleton_play searches it by name.
	animations:       []Skeleton_Animation,
	// allocator owns every string and slice. skeleton_destroy frees them.
	allocator:        runtime.Allocator,

	// pose_local holds the sampled bone local transforms after a play or update.
	pose_local:       []_Skeleton_Transform,
	// pose_world holds the composed bone world transforms.
	pose_world:       []_Skeleton_Transform,
	// pose_resolved marks bones whose world transform is current.
	pose_resolved:    []bool,
	// active_animation is the animation index, or -1 when no clip is active.
	active_animation: int,
	// time is the clip position in seconds.
	time:             f32,
	// playing is true while skeleton_update advances the clip.
	playing:          bool,
	// finished is true after a non-loop clip reached its duration.
	finished:         bool,
	// events holds queued events. poll_event reads from event_head.
	events:           [dynamic]Skeleton_Event,
	// event_head is the index of the next queued event to return.
	event_head:       int,
}

// skeleton_load_from_bytes parses a compiled rig JSON document. allocator owns
// every allocation, and skeleton_destroy frees them.
//
// The parse is strict. It rejects unknown fields, wrong types, unknown versions,
// repeated bone or animation names, parent or bone indices out of range, parent
// cycles, non-positive durations, tracks with no keys, keys outside
// `[0, duration]`, unsorted or repeated key times, events outside the duration,
// repeated event time and name pairs, and invalid tile rectangles. Bad input
// returns an error and leaves no allocation.
skeleton_load_from_bytes :: proc(
	data: []byte,
	allocator := context.allocator,
) -> (
	skeleton: Skeleton,
	err: Skeleton_Error,
) {
	root: json.Value
	if unmarshal_error := json.unmarshal(data, &root, json.Specification.JSON, allocator);
	   unmarshal_error != nil {
		return {}, .Invalid_JSON
	}
	defer json.destroy_value(root, allocator)

	object, object_ok := root.(json.Object)
	if !object_ok {
		return {}, .Invalid_JSON
	}

	parsed := Skeleton {
		allocator        = allocator,
		active_animation = _SKELETON_NO_ANIMATION,
	}
	load_error := _skeleton_load_object(object, &parsed)
	if load_error != .None {
		_skeleton_destroy_data(&parsed)
		return {}, load_error
	}
	_skeleton_pose_rebuild(&parsed)
	return parsed, .None
}

// skeleton_destroy frees every string and slice in skeleton. It is safe to call
// twice and safe on a zero skeleton.
skeleton_destroy :: proc(skeleton: ^Skeleton) {
	if skeleton == nil {
		return
	}
	_skeleton_destroy_data(skeleton)
	skeleton^ = {}
}

// skeleton_play starts the named clip at time 0 and queues its time-0 events.
// It returns false for an unknown name and leaves the current clip untouched.
skeleton_play :: proc(skeleton: ^Skeleton, name: string) -> bool {
	animation_index, found := _skeleton_find_animation(skeleton, name)
	if !found {
		return false
	}
	animation := &skeleton.animations[animation_index]
	skeleton.active_animation = animation_index
	skeleton.time = 0
	skeleton.playing = true
	skeleton.finished = false
	_skeleton_clear_events(skeleton)
	_skeleton_queue_events_between(skeleton, animation, -1, 0)
	_skeleton_pose_rebuild(skeleton)
	return true
}

// skeleton_stop stops playback, rewinds the active clip to time 0, and clears
// queued events. The active clip stays selected, so the pose shows its first
// frame.
skeleton_stop :: proc(skeleton: ^Skeleton) {
	skeleton.time = 0
	skeleton.playing = false
	skeleton.finished = false
	_skeleton_clear_events(skeleton)
	_skeleton_pose_rebuild(skeleton)
}

// skeleton_update advances the active clip by delta_time seconds and queues the
// events it crosses. A non-positive or non-finite delta does nothing, and so
// does an update while stopped.
//
// A looping clip queues each crossed cycle. When one update crosses more than
// SKELETON_MAX_LOOP_EVENTS boundaries, only the first 64 cycles queue their
// events, and the time is set with a modulo.
skeleton_update :: proc(skeleton: ^Skeleton, delta_time: f32) {
	if !skeleton.playing || delta_time <= 0 {
		return
	}
	if math.is_nan(delta_time) || math.is_inf(delta_time) {
		return
	}
	animation_index := skeleton.active_animation
	if animation_index < 0 || animation_index >= len(skeleton.animations) {
		return
	}
	animation := &skeleton.animations[animation_index]
	previous_time := skeleton.time

	if animation.loop {
		total_time := previous_time + delta_time
		cycle_ratio := total_time / animation.duration
		if cycle_ratio < 1 {
			_skeleton_queue_events_between(skeleton, animation, previous_time, total_time)
			skeleton.time = total_time
		} else {
			skeleton.time = math.mod_f32(total_time, animation.duration)
			_skeleton_queue_events_between(skeleton, animation, previous_time, animation.duration)

			cycle_count := 0
			final_cycle_time := skeleton.time
			if cycle_ratio >= f32(SKELETON_MAX_LOOP_EVENTS) {
				// The current partial cycle already queued its share above, so
				// process one cycle less than the cap.
				cycle_count = SKELETON_MAX_LOOP_EVENTS - 1
				final_cycle_time = animation.duration
			} else {
				cycle_count = int(cycle_ratio)
			}
			for cycle in 0 ..< cycle_count {
				_skeleton_queue_events_between(skeleton, animation, -1, 0)
				if cycle + 1 < cycle_count {
					_skeleton_queue_events_between(skeleton, animation, 0, animation.duration)
				} else {
					_skeleton_queue_events_between(skeleton, animation, 0, final_cycle_time)
				}
			}
		}
	} else {
		total_time := previous_time + delta_time
		if total_time >= animation.duration {
			_skeleton_queue_events_between(skeleton, animation, previous_time, animation.duration)
			skeleton.time = animation.duration
			skeleton.playing = false
			skeleton.finished = true
		} else {
			_skeleton_queue_events_between(skeleton, animation, previous_time, total_time)
			skeleton.time = total_time
		}
	}
	_skeleton_pose_rebuild(skeleton)
}

// Skeleton_Flip selects whether skeleton_draw mirrors the pose horizontally.
Skeleton_Flip :: enum {
	// None draws the pose as authored.
	None,
	// Horizontal mirrors the pose around the draw position on the x axis.
	Horizontal,
}

// skeleton_draw draws every slot in compiled order with texture. position is
// added to each slot world position, and tint multiplies the colors. A zero
// texture draws nothing, and slots with a zero tile size are skipped. With
// flip = .Horizontal, the pose is mirrored around position, so the hero can
// face left.
skeleton_draw :: proc(
	skeleton: ^Skeleton,
	texture: Texture,
	position: Vec2 = {},
	tint: Color = COLOR_WHITE,
	flip: Skeleton_Flip = .None,
) {
	if texture == {} {
		return
	}
	for slot in skeleton.slots {
		if slot.tile.source.w <= 0 || slot.tile.source.h <= 0 {
			continue
		}
		world := _skeleton_slot_world_transform(skeleton, slot)
		destination, origin, source, rotation := _skeleton_slot_draw_rect(
			slot,
			world,
			position,
			flip == .Horizontal,
		)
		texture_draw_fit(texture, source, destination, origin, rotation, tint)
	}
}

// skeleton_poll_event returns the next queued event and marks it consumed.
// found is false when the queue is empty. Events arrive in time order.
skeleton_poll_event :: proc(skeleton: ^Skeleton) -> (event: Skeleton_Event, found: bool) {
	if skeleton.event_head >= len(skeleton.events) {
		return {}, false
	}
	event = skeleton.events[skeleton.event_head]
	skeleton.event_head += 1
	if skeleton.event_head >= len(skeleton.events) {
		clear(&skeleton.events)
		skeleton.event_head = 0
	}
	return event, true
}

// skeleton_bone_count returns how many bones the skeleton has.
skeleton_bone_count :: proc(skeleton: ^Skeleton) -> int {
	return len(skeleton.bones)
}

// skeleton_slot_count returns how many draw slots the skeleton has.
skeleton_slot_count :: proc(skeleton: ^Skeleton) -> int {
	return len(skeleton.slots)
}

// skeleton_bone_world_transform returns the current world transform of a bone.
// rotation is in radians. An out-of-range index returns a zero transform.
skeleton_bone_world_transform :: proc(
	skeleton: ^Skeleton,
	index: int,
) -> (
	position: Vec2,
	rotation: f32,
	scale: Vec2,
) {
	if index < 0 || index >= len(skeleton.pose_world) {
		return {}, 0, {}
	}
	world := skeleton.pose_world[index]
	return world.position, world.rotation, world.scale
}

// skeleton_is_playing returns true while updates advance the active clip.
skeleton_is_playing :: proc(skeleton: ^Skeleton) -> bool {
	return skeleton.playing
}

// skeleton_is_finished returns true after a non-loop clip reached its duration.
skeleton_is_finished :: proc(skeleton: ^Skeleton) -> bool {
	return skeleton.finished
}

// skeleton_time returns the active clip position in seconds. It stays 0 while
// no clip is active.
skeleton_time :: proc(skeleton: ^Skeleton) -> f32 {
	return skeleton.time
}

@(private)
_skeleton_find_animation :: proc(skeleton: ^Skeleton, name: string) -> (index: int, found: bool) {
	for animation, animation_index in skeleton.animations {
		if animation.name == name {
			return animation_index, true
		}
	}
	return -1, false
}

@(private)
_skeleton_clear_events :: proc(skeleton: ^Skeleton) {
	clear(&skeleton.events)
	skeleton.event_head = 0
}

@(private)
_skeleton_queue_event :: proc(
	skeleton: ^Skeleton,
	animation: ^Skeleton_Animation,
	event_index: int,
) {
	source_event := animation.events[event_index]
	needed := len(skeleton.events) + 1
	if needed > cap(skeleton.events) {
		if reserve_error := runtime.reserve_dynamic_array(&skeleton.events, needed);
		   reserve_error != .None {
			return
		}
	}
	append(&skeleton.events, Skeleton_Event{name = source_event.name, time = source_event.time})
}

@(private)
_skeleton_queue_events_between :: proc(
	skeleton: ^Skeleton,
	animation: ^Skeleton_Animation,
	from_time: f32,
	to_time: f32,
) {
	if to_time < from_time {
		return
	}
	for event, event_index in animation.events {
		if event.time > to_time {
			break
		}
		if event.time > from_time {
			_skeleton_queue_event(skeleton, animation, event_index)
		}
	}
}

@(private)
_skeleton_pose_rebuild :: proc(skeleton: ^Skeleton) {
	bone_count := len(skeleton.bones)
	if len(skeleton.pose_local) != bone_count ||
	   len(skeleton.pose_world) != bone_count ||
	   len(skeleton.pose_resolved) != bone_count {
		return
	}

	for bone, bone_index in skeleton.bones {
		skeleton.pose_local[bone_index] = _Skeleton_Transform {
			position = bone.offset,
			rotation = bone.rotation,
			scale    = bone.scale,
		}
	}

	if skeleton.active_animation >= 0 && skeleton.active_animation < len(skeleton.animations) {
		animation := &skeleton.animations[skeleton.active_animation]
		for track in animation.tracks {
			if track.bone < 0 || track.bone >= bone_count {
				continue
			}
			local := &skeleton.pose_local[track.bone]
			local.rotation += _skeleton_animation_sample_rotation(track.rotate, skeleton.time)
			local.position += _skeleton_animation_sample_translate(track.translate, skeleton.time)
			local.scale *= _skeleton_animation_sample_scale(track.scale, skeleton.time)
		}
	}

	_skeleton_pose_rebuild_world(skeleton)
}

@(private)
_skeleton_pose_rebuild_world :: proc(skeleton: ^Skeleton) {
	bone_count := len(skeleton.bones)
	if len(skeleton.pose_local) != bone_count ||
	   len(skeleton.pose_world) != bone_count ||
	   len(skeleton.pose_resolved) != bone_count {
		return
	}

	for &resolved in skeleton.pose_resolved {
		resolved = false
	}
	remaining := bone_count
	for remaining > 0 {
		resolved_any := false
		for bone, bone_index in skeleton.bones {
			if skeleton.pose_resolved[bone_index] {
				continue
			}
			if bone.parent >= 0 && !skeleton.pose_resolved[bone.parent] {
				continue
			}
			parent := _Skeleton_Transform {
				scale = {1, 1},
			}
			if bone.parent >= 0 {
				parent = skeleton.pose_world[bone.parent]
			}
			skeleton.pose_world[bone_index] = _skeleton_compose_transform(
				parent,
				skeleton.pose_local[bone_index],
			)
			skeleton.pose_resolved[bone_index] = true
			remaining -= 1
			resolved_any = true
		}
		if !resolved_any {
			break
		}
	}
}

@(private)
_skeleton_compose_transform :: proc(
	parent: _Skeleton_Transform,
	local: _Skeleton_Transform,
) -> _Skeleton_Transform {
	return _Skeleton_Transform {
		position = parent.position + vec_rotate(local.position * parent.scale, parent.rotation),
		rotation = parent.rotation + local.rotation,
		scale = parent.scale * local.scale,
	}
}

@(private)
_skeleton_slot_world_transform :: proc(
	skeleton: ^Skeleton,
	slot: Skeleton_Slot,
) -> _Skeleton_Transform {
	parent := _Skeleton_Transform {
		scale = {1, 1},
	}
	if slot.bone >= 0 && slot.bone < len(skeleton.pose_world) {
		parent = skeleton.pose_world[slot.bone]
	}
	local := _Skeleton_Transform {
		position = slot.offset,
		rotation = slot.rotation,
		scale    = slot.scale,
	}
	return _skeleton_compose_transform(parent, local)
}

@(private)
_skeleton_slot_draw_rect :: proc(
	slot: Skeleton_Slot,
	world: _Skeleton_Transform,
	position: Vec2,
	flip_x: bool,
) -> (
	destination: Rect,
	origin: Vec2,
	source: Rect,
	rotation: f32,
) {
	scale := Vec2{abs(world.scale.x), abs(world.scale.y)}
	origin = Vec2{slot.tile.origin.x * scale.x, slot.tile.origin.y * scale.y}
	destination = Rect {
		x = position.x + world.position.x,
		y = position.y + world.position.y,
		w = slot.tile.source.w * scale.x,
		h = slot.tile.source.h * scale.y,
	}
	source = slot.tile.source
	rotation = world.rotation
	if flip_x {
		// Mirror the slot around position. A negative source width flips the
		// tile, and the mirrored pivot moves to the other side of the rect.
		destination.x = position.x - world.position.x
		origin.x = destination.w - origin.x
		source.w = -source.w
		rotation = -rotation
	}
	return destination, origin, source, rotation
}

@(private)
_skeleton_load_object :: proc(object: json.Object, skeleton: ^Skeleton) -> Skeleton_Error {
	if field_error := _skeleton_check_fields(
		object,
		{"version", "name", "atlas", "bones", "slots", "animations"},
	); field_error != .None {
		return field_error
	}

	version_value, version_error := _skeleton_required_field(object, "version")
	if version_error != .None {
		return version_error
	}
	version, version_ok := _skeleton_json_int(version_value)
	if !version_ok {
		return .Invalid_Field
	}
	if version != SKELETON_SCHEMA_VERSION {
		return .Unsupported_Version
	}

	name, name_error := _skeleton_required_string(object, "name")
	if name_error != .None {
		return name_error
	}
	if name == "" {
		return .Invalid_Field
	}
	skeleton.name, name_error = _skeleton_clone_string(name, skeleton.allocator)
	if name_error != .None {
		return name_error
	}

	atlas, atlas_error := _skeleton_required_string(object, "atlas")
	if atlas_error != .None {
		return atlas_error
	}
	if atlas == "" {
		return .Invalid_Field
	}
	skeleton.atlas, atlas_error = _skeleton_clone_string(atlas, skeleton.allocator)
	if atlas_error != .None {
		return atlas_error
	}

	bones_value, bones_error := _skeleton_required_field(object, "bones")
	if bones_error != .None {
		return bones_error
	}
	bones_array, bones_ok := bones_value.(json.Array)
	if !bones_ok {
		return .Invalid_Field
	}
	bones, bones_make_error := _skeleton_make_slice(
		[]Skeleton_Bone,
		len(bones_array),
		skeleton.allocator,
	)
	if bones_make_error != .None {
		return bones_make_error
	}
	skeleton.bones = bones
	for element, bone_index in bones_array {
		bone_object, bone_ok := element.(json.Object)
		if !bone_ok {
			return .Invalid_Field
		}
		bone, bone_error := _skeleton_parse_bone(bone_object, skeleton.allocator)
		if bone_error != .None {
			return bone_error
		}
		for previous_index in 0 ..< bone_index {
			if skeleton.bones[previous_index].name == bone.name {
				delete(bone.name, skeleton.allocator)
				return .Duplicate_Name
			}
		}
		skeleton.bones[bone_index] = bone
	}

	for bone, bone_index in skeleton.bones {
		if bone.parent < -1 || bone.parent >= len(skeleton.bones) {
			return .Invalid_Field
		}
		steps := 0
		parent := bone.parent
		for parent >= 0 {
			if parent == bone_index {
				return .Invalid_Field
			}
			steps += 1
			if parent >= len(skeleton.bones) || steps > len(skeleton.bones) {
				return .Invalid_Field
			}
			parent = skeleton.bones[parent].parent
		}
	}

	slots_value, slots_error := _skeleton_required_field(object, "slots")
	if slots_error != .None {
		return slots_error
	}
	slots_array, slots_ok := slots_value.(json.Array)
	if !slots_ok {
		return .Invalid_Field
	}
	slots, slots_make_error := _skeleton_make_slice(
		[]Skeleton_Slot,
		len(slots_array),
		skeleton.allocator,
	)
	if slots_make_error != .None {
		return slots_make_error
	}
	skeleton.slots = slots
	for element, slot_index in slots_array {
		slot_object, slot_ok := element.(json.Object)
		if !slot_ok {
			return .Invalid_Field
		}
		slot, slot_error := _skeleton_parse_slot(
			slot_object,
			len(skeleton.bones),
			skeleton.allocator,
		)
		if slot_error != .None {
			return slot_error
		}
		skeleton.slots[slot_index] = slot
	}

	animations_value, animations_error := _skeleton_required_field(object, "animations")
	if animations_error != .None {
		return animations_error
	}
	animations_array, animations_ok := animations_value.(json.Array)
	if !animations_ok {
		return .Invalid_Field
	}
	animations, animations_make_error := _skeleton_make_slice(
		[]Skeleton_Animation,
		len(animations_array),
		skeleton.allocator,
	)
	if animations_make_error != .None {
		return animations_make_error
	}
	skeleton.animations = animations
	for element, animation_index in animations_array {
		animation_object, animation_ok := element.(json.Object)
		if !animation_ok {
			return .Invalid_Field
		}
		animation, animation_error := _skeleton_parse_animation(
			animation_object,
			len(skeleton.bones),
			skeleton.allocator,
		)
		if animation_error != .None {
			return animation_error
		}
		for previous_index in 0 ..< animation_index {
			if skeleton.animations[previous_index].name == animation.name {
				_skeleton_destroy_animation(&animation, skeleton.allocator)
				return .Duplicate_Name
			}
		}
		skeleton.animations[animation_index] = animation
	}

	return _skeleton_allocate_pose(skeleton)
}

@(private)
_skeleton_allocate_pose :: proc(skeleton: ^Skeleton) -> Skeleton_Error {
	bone_count := len(skeleton.bones)
	pose_local, local_error := _skeleton_make_slice(
		[]_Skeleton_Transform,
		bone_count,
		skeleton.allocator,
	)
	if local_error != .None {
		return local_error
	}
	skeleton.pose_local = pose_local

	pose_world, world_error := _skeleton_make_slice(
		[]_Skeleton_Transform,
		bone_count,
		skeleton.allocator,
	)
	if world_error != .None {
		return world_error
	}
	skeleton.pose_world = pose_world

	pose_resolved, resolved_error := _skeleton_make_slice([]bool, bone_count, skeleton.allocator)
	if resolved_error != .None {
		return resolved_error
	}
	skeleton.pose_resolved = pose_resolved

	events, events_error := runtime.make_dynamic_array([dynamic]Skeleton_Event, skeleton.allocator)
	if events_error != .None {
		return .Allocation_Failed
	}
	skeleton.events = events
	return .None
}

@(private)
_skeleton_parse_bone :: proc(
	object: json.Object,
	allocator: runtime.Allocator,
) -> (
	bone: Skeleton_Bone,
	err: Skeleton_Error,
) {
	if field_error := _skeleton_check_fields(
		object,
		{"name", "parent", "offset", "rotation", "scale", "length"},
	); field_error != .None {
		return {}, field_error
	}

	name, name_error := _skeleton_required_string(object, "name")
	if name_error != .None {
		return {}, name_error
	}
	if name == "" {
		return {}, .Invalid_Field
	}
	parent, parent_error := _skeleton_required_int(object, "parent")
	if parent_error != .None {
		return {}, parent_error
	}
	offset, offset_error := _skeleton_required_vec2(object, "offset")
	if offset_error != .None {
		return {}, offset_error
	}
	rotation_degrees, rotation_error := _skeleton_required_float(object, "rotation")
	if rotation_error != .None {
		return {}, rotation_error
	}
	scale, scale_error := _skeleton_required_vec2(object, "scale")
	if scale_error != .None {
		return {}, scale_error
	}
	length, length_error := _skeleton_required_float(object, "length")
	if length_error != .None {
		return {}, length_error
	}

	cloned_name, clone_error := _skeleton_clone_string(name, allocator)
	if clone_error != .None {
		return {}, clone_error
	}
	return Skeleton_Bone {
			name = cloned_name,
			parent = parent,
			offset = offset,
			rotation = _skeleton_animation_degrees_to_radians(rotation_degrees),
			scale = scale,
			length = length,
		},
		.None
}

@(private)
_skeleton_parse_slot :: proc(
	object: json.Object,
	bone_count: int,
	allocator: runtime.Allocator,
) -> (
	slot: Skeleton_Slot,
	err: Skeleton_Error,
) {
	if field_error := _skeleton_check_fields(
		object,
		{"part", "bone", "offset", "rotation", "scale", "z", "tile"},
	); field_error != .None {
		return {}, field_error
	}

	part, part_error := _skeleton_required_string(object, "part")
	if part_error != .None {
		return {}, part_error
	}
	if part == "" {
		return {}, .Invalid_Field
	}
	bone, bone_error := _skeleton_required_int(object, "bone")
	if bone_error != .None {
		return {}, bone_error
	}
	if bone < 0 || bone >= bone_count {
		return {}, .Invalid_Field
	}
	offset, offset_error := _skeleton_required_vec2(object, "offset")
	if offset_error != .None {
		return {}, offset_error
	}
	rotation_degrees, rotation_error := _skeleton_required_float(object, "rotation")
	if rotation_error != .None {
		return {}, rotation_error
	}
	scale, scale_error := _skeleton_required_vec2(object, "scale")
	if scale_error != .None {
		return {}, scale_error
	}
	z, z_error := _skeleton_required_int(object, "z")
	if z_error != .None {
		return {}, z_error
	}

	tile_value, tile_error := _skeleton_required_field(object, "tile")
	if tile_error != .None {
		return {}, tile_error
	}
	tile_object, tile_ok := tile_value.(json.Object)
	if !tile_ok {
		return {}, .Invalid_Field
	}
	if field_error := _skeleton_check_fields(tile_object, {"source", "origin"});
	   field_error != .None {
		return {}, field_error
	}

	source_value, source_error := _skeleton_required_field(tile_object, "source")
	if source_error != .None {
		return {}, source_error
	}
	source_array, source_ok := source_value.(json.Array)
	if !source_ok || len(source_array) != 4 {
		return {}, .Invalid_Field
	}
	source_x, source_x_ok := _skeleton_json_int(source_array[0])
	source_y, source_y_ok := _skeleton_json_int(source_array[1])
	source_w, source_w_ok := _skeleton_json_int(source_array[2])
	source_h, source_h_ok := _skeleton_json_int(source_array[3])
	if !source_x_ok || !source_y_ok || !source_w_ok || !source_h_ok {
		return {}, .Invalid_Field
	}
	if source_x < 0 || source_y < 0 || source_w <= 0 || source_h <= 0 {
		return {}, .Invalid_Field
	}

	origin, origin_error := _skeleton_required_vec2(tile_object, "origin")
	if origin_error != .None {
		return {}, origin_error
	}

	cloned_part, clone_error := _skeleton_clone_string(part, allocator)
	if clone_error != .None {
		return {}, clone_error
	}
	return Skeleton_Slot {
			part = cloned_part,
			bone = bone,
			offset = offset,
			rotation = _skeleton_animation_degrees_to_radians(rotation_degrees),
			scale = scale,
			z = z,
			tile = Skeleton_Tile {
				source = Rect{f32(source_x), f32(source_y), f32(source_w), f32(source_h)},
				origin = origin,
			},
		},
		.None
}

@(private)
_skeleton_parse_animation :: proc(
	object: json.Object,
	bone_count: int,
	allocator: runtime.Allocator,
) -> (
	animation: Skeleton_Animation,
	err: Skeleton_Error,
) {
	if field_error := _skeleton_check_fields(
		object,
		{"name", "duration", "loop", "tracks", "events"},
	); field_error != .None {
		return {}, field_error
	}

	name, name_error := _skeleton_required_string(object, "name")
	if name_error != .None {
		return {}, name_error
	}
	if name == "" {
		return {}, .Invalid_Field
	}
	duration, duration_error := _skeleton_required_float(object, "duration")
	if duration_error != .None {
		return {}, duration_error
	}
	if duration <= 0 {
		return {}, .Invalid_Field
	}
	loop, loop_error := _skeleton_required_bool(object, "loop")
	if loop_error != .None {
		return {}, loop_error
	}

	tracks_value, tracks_error := _skeleton_required_field(object, "tracks")
	if tracks_error != .None {
		return {}, tracks_error
	}
	tracks_array, tracks_ok := tracks_value.(json.Array)
	if !tracks_ok {
		return {}, .Invalid_Field
	}
	events_value, events_error := _skeleton_required_field(object, "events")
	if events_error != .None {
		return {}, events_error
	}

	cloned_name, clone_error := _skeleton_clone_string(name, allocator)
	if clone_error != .None {
		return {}, clone_error
	}
	parsed := Skeleton_Animation {
		name     = cloned_name,
		duration = duration,
		loop     = loop,
	}
	ok := false
	defer if !ok {
		_skeleton_destroy_animation(&parsed, allocator)
	}

	tracks, tracks_make_error := _skeleton_make_slice(
		[]Skeleton_Track,
		len(tracks_array),
		allocator,
	)
	if tracks_make_error != .None {
		return {}, tracks_make_error
	}
	parsed.tracks = tracks
	for element, track_index in tracks_array {
		track_object, track_ok := element.(json.Object)
		if !track_ok {
			return {}, .Invalid_Field
		}
		track, track_error := _skeleton_parse_track(track_object, bone_count, duration, allocator)
		if track_error != .None {
			return {}, track_error
		}
		for previous_index in 0 ..< track_index {
			if parsed.tracks[previous_index].bone == track.bone {
				_skeleton_track_destroy(&track, allocator)
				return {}, .Invalid_Field
			}
		}
		parsed.tracks[track_index] = track
	}

	events, events_parse_error := _skeleton_parse_events(events_value, duration, allocator)
	if events_parse_error != .None {
		return {}, events_parse_error
	}
	parsed.events = events
	ok = true
	return parsed, .None
}

@(private)
_skeleton_parse_track :: proc(
	object: json.Object,
	bone_count: int,
	duration: f32,
	allocator: runtime.Allocator,
) -> (
	track: Skeleton_Track,
	err: Skeleton_Error,
) {
	if field_error := _skeleton_check_fields(object, {"bone", "rotate", "translate", "scale"});
	   field_error != .None {
		return {}, field_error
	}

	bone, bone_error := _skeleton_required_int(object, "bone")
	if bone_error != .None {
		return {}, bone_error
	}
	if bone < 0 || bone >= bone_count {
		return {}, .Invalid_Field
	}

	parsed := Skeleton_Track {
		bone = bone,
	}
	ok := false
	defer if !ok {
		_skeleton_track_destroy(&parsed, allocator)
	}

	if rotate_value, rotate_found := object["rotate"]; rotate_found {
		keys, keys_error := _skeleton_parse_rotate_keys(rotate_value, duration, allocator)
		if keys_error != .None {
			return {}, keys_error
		}
		parsed.rotate = keys
	}
	if translate_value, translate_found := object["translate"]; translate_found {
		keys, keys_error := _skeleton_parse_vec2_keys(translate_value, duration, allocator)
		if keys_error != .None {
			return {}, keys_error
		}
		parsed.translate = keys
	}
	if scale_value, scale_found := object["scale"]; scale_found {
		keys, keys_error := _skeleton_parse_vec2_keys(scale_value, duration, allocator)
		if keys_error != .None {
			return {}, keys_error
		}
		parsed.scale = keys
	}
	if len(parsed.rotate) == 0 && len(parsed.translate) == 0 && len(parsed.scale) == 0 {
		return {}, .Invalid_Field
	}
	ok = true
	return parsed, .None
}

@(private)
_skeleton_parse_rotate_keys :: proc(
	value: json.Value,
	duration: f32,
	allocator: runtime.Allocator,
) -> (
	keys: []Skeleton_Rotate_Key,
	err: Skeleton_Error,
) {
	array, array_ok := value.(json.Array)
	if !array_ok {
		return nil, .Invalid_Field
	}
	allocated, make_error := _skeleton_make_slice([]Skeleton_Rotate_Key, len(array), allocator)
	if make_error != .None {
		return nil, make_error
	}
	for element, key_index in array {
		key_object, key_ok := element.(json.Object)
		if !key_ok {
			delete(allocated, allocator)
			return nil, .Invalid_Field
		}
		if field_error := _skeleton_check_fields(key_object, {"time", "value"});
		   field_error != .None {
			delete(allocated, allocator)
			return nil, field_error
		}
		time, time_error := _skeleton_required_float(key_object, "time")
		if time_error != .None {
			delete(allocated, allocator)
			return nil, time_error
		}
		key_value, value_error := _skeleton_required_float(key_object, "value")
		if value_error != .None {
			delete(allocated, allocator)
			return nil, value_error
		}
		if time < 0 || time > duration {
			delete(allocated, allocator)
			return nil, .Invalid_Field
		}
		if key_index > 0 && time <= allocated[key_index - 1].time {
			delete(allocated, allocator)
			return nil, .Invalid_Field
		}
		allocated[key_index] = Skeleton_Rotate_Key {
			time  = time,
			value = _skeleton_animation_degrees_to_radians(key_value),
		}
	}
	return allocated, .None
}

@(private)
_skeleton_parse_vec2_keys :: proc(
	value: json.Value,
	duration: f32,
	allocator: runtime.Allocator,
) -> (
	keys: []Skeleton_Vec2_Key,
	err: Skeleton_Error,
) {
	array, array_ok := value.(json.Array)
	if !array_ok {
		return nil, .Invalid_Field
	}
	allocated, make_error := _skeleton_make_slice([]Skeleton_Vec2_Key, len(array), allocator)
	if make_error != .None {
		return nil, make_error
	}
	for element, key_index in array {
		key_object, key_ok := element.(json.Object)
		if !key_ok {
			delete(allocated, allocator)
			return nil, .Invalid_Field
		}
		if field_error := _skeleton_check_fields(key_object, {"time", "value"});
		   field_error != .None {
			delete(allocated, allocator)
			return nil, field_error
		}
		time, time_error := _skeleton_required_float(key_object, "time")
		if time_error != .None {
			delete(allocated, allocator)
			return nil, time_error
		}
		key_value, value_error := _skeleton_required_vec2(key_object, "value")
		if value_error != .None {
			delete(allocated, allocator)
			return nil, value_error
		}
		if time < 0 || time > duration {
			delete(allocated, allocator)
			return nil, .Invalid_Field
		}
		if key_index > 0 && time <= allocated[key_index - 1].time {
			delete(allocated, allocator)
			return nil, .Invalid_Field
		}
		allocated[key_index] = Skeleton_Vec2_Key {
			time  = time,
			value = key_value,
		}
	}
	return allocated, .None
}

@(private)
_skeleton_parse_events :: proc(
	value: json.Value,
	duration: f32,
	allocator: runtime.Allocator,
) -> (
	events: []Skeleton_Event_Key,
	err: Skeleton_Error,
) {
	array, array_ok := value.(json.Array)
	if !array_ok {
		return nil, .Invalid_Field
	}
	allocated, make_error := _skeleton_make_slice([]Skeleton_Event_Key, len(array), allocator)
	if make_error != .None {
		return nil, make_error
	}
	for element, event_index in array {
		object, object_ok := element.(json.Object)
		if !object_ok {
			_skeleton_event_keys_destroy(allocated, event_index, allocator)
			return nil, .Invalid_Field
		}
		if field_error := _skeleton_check_fields(object, {"time", "name"}); field_error != .None {
			_skeleton_event_keys_destroy(allocated, event_index, allocator)
			return nil, field_error
		}
		time, time_error := _skeleton_required_float(object, "time")
		if time_error != .None {
			_skeleton_event_keys_destroy(allocated, event_index, allocator)
			return nil, time_error
		}
		if time < 0 || time > duration {
			_skeleton_event_keys_destroy(allocated, event_index, allocator)
			return nil, .Invalid_Field
		}
		name, name_error := _skeleton_required_string(object, "name")
		if name_error != .None {
			_skeleton_event_keys_destroy(allocated, event_index, allocator)
			return nil, name_error
		}
		if name == "" {
			_skeleton_event_keys_destroy(allocated, event_index, allocator)
			return nil, .Invalid_Field
		}
		if event_index > 0 {
			previous := allocated[event_index - 1]
			if time < previous.time ||
			   (time == previous.time && strings.compare(previous.name, name) >= 0) {
				_skeleton_event_keys_destroy(allocated, event_index, allocator)
				return nil, .Invalid_Field
			}
		}
		cloned_name, clone_error := _skeleton_clone_string(name, allocator)
		if clone_error != .None {
			_skeleton_event_keys_destroy(allocated, event_index, allocator)
			return nil, clone_error
		}
		allocated[event_index] = Skeleton_Event_Key {
			time = time,
			name = cloned_name,
		}
	}
	return allocated, .None
}

@(private)
_skeleton_event_keys_destroy :: proc(
	events: []Skeleton_Event_Key,
	filled_count: int,
	allocator: runtime.Allocator,
) {
	for index in 0 ..< filled_count {
		delete(events[index].name, allocator)
	}
	delete(events, allocator)
}

@(private)
_skeleton_destroy_animation :: proc(animation: ^Skeleton_Animation, allocator: runtime.Allocator) {
	for &track in animation.tracks {
		_skeleton_track_destroy(&track, allocator)
	}
	delete(animation.tracks, allocator)
	for &event in animation.events {
		delete(event.name, allocator)
	}
	delete(animation.events, allocator)
	delete(animation.name, allocator)
	animation^ = {}
}

@(private)
_skeleton_track_destroy :: proc(track: ^Skeleton_Track, allocator: runtime.Allocator) {
	delete(track.rotate, allocator)
	delete(track.translate, allocator)
	delete(track.scale, allocator)
	track^ = {}
}

@(private)
_skeleton_destroy_data :: proc(skeleton: ^Skeleton) {
	allocator := skeleton.allocator
	for &bone in skeleton.bones {
		delete(bone.name, allocator)
	}
	delete(skeleton.bones, allocator)
	for &slot in skeleton.slots {
		delete(slot.part, allocator)
	}
	delete(skeleton.slots, allocator)
	for &animation in skeleton.animations {
		_skeleton_destroy_animation(&animation, allocator)
	}
	delete(skeleton.animations, allocator)
	delete(skeleton.name, allocator)
	delete(skeleton.atlas, allocator)
	delete(skeleton.pose_local, allocator)
	delete(skeleton.pose_world, allocator)
	delete(skeleton.pose_resolved, allocator)
	delete(skeleton.events)
	skeleton.events = {}
}

@(private)
_skeleton_make_slice :: proc(
	$T: typeid/[]$E,
	count: int,
	allocator: runtime.Allocator,
) -> (
	slice: T,
	err: Skeleton_Error,
) {
	if count <= 0 {
		return nil, .None
	}
	result, allocator_error := runtime.make_slice(T, count, allocator)
	if allocator_error != .None {
		return nil, .Allocation_Failed
	}
	return result, .None
}

@(private)
_skeleton_clone_string :: proc(
	value: string,
	allocator: runtime.Allocator,
) -> (
	cloned: string,
	err: Skeleton_Error,
) {
	if value == "" {
		return "", .None
	}
	result, allocator_error := strings.clone(value, allocator)
	if allocator_error != .None {
		return "", .Allocation_Failed
	}
	return result, .None
}

@(private)
_skeleton_check_fields :: proc(object: json.Object, allowed: []string) -> Skeleton_Error {
	for field_name in object {
		known := false
		for allowed_name in allowed {
			if field_name == allowed_name {
				known = true
				break
			}
		}
		if !known {
			return .Invalid_Field
		}
	}
	return .None
}

@(private)
_skeleton_required_field :: proc(
	object: json.Object,
	name: string,
) -> (
	value: json.Value,
	err: Skeleton_Error,
) {
	found_value, found := object[name]
	if !found {
		return {}, .Missing_Field
	}
	return found_value, .None
}

@(private)
_skeleton_required_string :: proc(
	object: json.Object,
	name: string,
) -> (
	value: string,
	err: Skeleton_Error,
) {
	field_value, field_error := _skeleton_required_field(object, name)
	if field_error != .None {
		return "", field_error
	}
	text, text_ok := _skeleton_json_string(field_value)
	if !text_ok {
		return "", .Invalid_Field
	}
	return text, .None
}

@(private)
_skeleton_required_int :: proc(
	object: json.Object,
	name: string,
) -> (
	value: int,
	err: Skeleton_Error,
) {
	field_value, field_error := _skeleton_required_field(object, name)
	if field_error != .None {
		return 0, field_error
	}
	number, number_ok := _skeleton_json_int(field_value)
	if !number_ok {
		return 0, .Invalid_Field
	}
	return number, .None
}

@(private)
_skeleton_required_float :: proc(
	object: json.Object,
	name: string,
) -> (
	value: f32,
	err: Skeleton_Error,
) {
	field_value, field_error := _skeleton_required_field(object, name)
	if field_error != .None {
		return 0, field_error
	}
	number, number_ok := _skeleton_json_float(field_value)
	if !number_ok {
		return 0, .Invalid_Field
	}
	return number, .None
}

@(private)
_skeleton_required_bool :: proc(
	object: json.Object,
	name: string,
) -> (
	value: bool,
	err: Skeleton_Error,
) {
	field_value, field_error := _skeleton_required_field(object, name)
	if field_error != .None {
		return false, field_error
	}
	boolean, boolean_ok := _skeleton_json_bool(field_value)
	if !boolean_ok {
		return false, .Invalid_Field
	}
	return boolean, .None
}

@(private)
_skeleton_required_vec2 :: proc(
	object: json.Object,
	name: string,
) -> (
	value: Vec2,
	err: Skeleton_Error,
) {
	field_value, field_error := _skeleton_required_field(object, name)
	if field_error != .None {
		return {}, field_error
	}
	vector, vector_ok := _skeleton_json_vec2(field_value)
	if !vector_ok {
		return {}, .Invalid_Field
	}
	return vector, .None
}

@(private)
_skeleton_json_string :: proc(value: json.Value) -> (result: string, ok: bool) {
	text, text_ok := value.(json.String)
	if !text_ok {
		return "", false
	}
	return string(text), true
}

@(private)
_skeleton_json_int :: proc(value: json.Value) -> (result: int, ok: bool) {
	number, number_ok := value.(json.Integer)
	if !number_ok {
		return 0, false
	}
	return int(number), true
}

@(private)
_skeleton_json_bool :: proc(value: json.Value) -> (result: bool, ok: bool) {
	boolean, boolean_ok := value.(json.Boolean)
	if !boolean_ok {
		return false, false
	}
	return bool(boolean), true
}

@(private)
_skeleton_json_float :: proc(value: json.Value) -> (result: f32, ok: bool) {
	number := f64(0)
	switch variant in value {
	case json.Integer:
		number = f64(variant)
	case json.Float:
		number = f64(variant)
	case json.Null, json.Boolean, json.String, json.Array, json.Object:
		return 0, false
	}
	result = f32(number)
	if math.is_nan(result) || math.is_inf(result) {
		return 0, false
	}
	return result, true
}

@(private)
_skeleton_json_vec2 :: proc(value: json.Value) -> (result: Vec2, ok: bool) {
	array, array_ok := value.(json.Array)
	if !array_ok || len(array) != 2 {
		return {}, false
	}
	x, x_ok := _skeleton_json_float(array[0])
	y, y_ok := _skeleton_json_float(array[1])
	if !x_ok || !y_ok {
		return {}, false
	}
	return {x, y}, true
}
