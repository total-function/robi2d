package assetlib

import "base:runtime"
import "core:encoding/json"
import "core:fmt"
import "core:math"
import "core:slice"
import "core:strings"

// RIG_SCHEMA_VERSION is the version a .rig.json document must declare.
RIG_SCHEMA_VERSION :: 1

// Rig_Error names a recoverable rig parse or compile failure.
Rig_Error :: enum {
	None,
	Read_Failed,
	Invalid_JSON,
	Missing_Field,
	Invalid_Field,
	Unsupported_Version,
	Duplicate_Name,
	Missing_Bone,
	Missing_Part,
	Parent_Cycle,
	Duplicate_Key,
	Invalid_Time,
	Invalid_Event,
	Allocation_Failed,
}

// rig_error_string returns a short message for a rig error.
rig_error_string :: proc(err: Rig_Error) -> string {
	switch err {
	case .None:
		return "none"
	case .Read_Failed:
		return "rig file read failed"
	case .Invalid_JSON:
		return "rig file is not valid JSON"
	case .Missing_Field:
		return "rig field is missing"
	case .Invalid_Field:
		return "rig field has the wrong type or value"
	case .Unsupported_Version:
		return "unsupported rig schema version"
	case .Duplicate_Name:
		return "a rig name appears more than once"
	case .Missing_Bone:
		return "a rig bone does not exist"
	case .Missing_Part:
		return "a rig part does not exist in the art sheet"
	case .Parent_Cycle:
		return "a bone parent cycle was found"
	case .Duplicate_Key:
		return "a track has two keys at the same time"
	case .Invalid_Time:
		return "a key time is outside the animation duration"
	case .Invalid_Event:
		return "an event time is outside the animation duration"
	case .Allocation_Failed:
		return "allocation failed"
	}
	return "unknown rig error"
}

// Rig_Key is one rotation key. time is in seconds and value is in degrees.
Rig_Key :: struct {
	time:  f64,
	value: f64,
}

// Rig_Vec_Key is one translate or scale key.
Rig_Vec_Key :: struct {
	time:  f64,
	value: Vec2,
}

// Rig_Compiled_Vec_Key is one translate or scale key in compiled output.
Rig_Compiled_Vec_Key :: struct {
	time:  f64,
	value: [2]f64,
}

// Rig_Source_Bone is one bone from a .rig.json source.
//
// parent_name is empty for a root. It is resolved to parent during parsing.
Rig_Source_Bone :: struct {
	name:        string,
	parent_name: string,
	parent:      int,
	offset:      Vec2,
	rotation:    f64,
	scale:       Vec2,
	length:      f64,
}

// Rig_Source_Slot is one slot from a .rig.json source.
//
// bone_name is resolved to bone during parsing. source_order keeps the order
// the slot appeared in the source.
Rig_Source_Slot :: struct {
	part:         string,
	bone_name:    string,
	bone:         int,
	offset:       Vec2,
	rotation:     f64,
	scale:        Vec2,
	z:            int,
	source_order: int,
}

// Rig_Source_Track is one animation track from a .rig.json source.
//
// bone_name is resolved to bone during parsing. A channel with no keys is
// empty.
Rig_Source_Track :: struct {
	bone_name: string,
	bone:      int,
	rotate:    []Rig_Key,
	translate: []Rig_Vec_Key,
	scale:     []Rig_Vec_Key,
}

// Rig_Event is one animation event. time is in seconds.
Rig_Event :: struct {
	time: f64,
	name: string,
}

// Rig_Source_Animation is one animation from a .rig.json source.
Rig_Source_Animation :: struct {
	name:     string,
	duration: f64,
	loop:     bool,
	tracks:   []Rig_Source_Track,
	events:   []Rig_Event,
}

// Rig_Source is one parsed .rig.json document.
//
// Every string and slice is owned by the caller and is freed with
// rig_source_destroy.
Rig_Source :: struct {
	version:    int,
	name:       string,
	art:        string,
	output:     string,
	bones:      []Rig_Source_Bone,
	slots:      []Rig_Source_Slot,
	animations: []Rig_Source_Animation,
}

// Rig_Atlas_Tile is one atlas tile that a compiled rig can bind to.
//
// part matches a slot part name. source is the atlas pixel rect. origin is the
// tile pivot in atlas pixels.
Rig_Atlas_Tile :: struct {
	part:   string,
	source: [4]int,
	origin: [2]f64,
}

// Rig_Tile is one tile in a compiled rig.
Rig_Tile :: struct {
	source: [4]int,
	origin: [2]f64,
}

// Rig_Compiled_Bone is one bone in a compiled rig.
//
// parent is a bone index, or -1 for a root.
Rig_Compiled_Bone :: struct {
	name:     string,
	parent:   int,
	offset:   [2]f64,
	rotation: f64,
	scale:    [2]f64,
	length:   f64,
}

// Rig_Compiled_Slot is one slot in a compiled rig.
//
// bone is a bone index. Slots are stored in draw order, sorted by z then by
// source order.
Rig_Compiled_Slot :: struct {
	part:     string,
	bone:     int,
	offset:   [2]f64,
	rotation: f64,
	scale:    [2]f64,
	z:        int,
	tile:     Rig_Tile,
}

// Rig_Compiled_Track is one animation track in a compiled rig.
//
// bone is a bone index. A channel with no keys is omitted from the JSON.
Rig_Compiled_Track :: struct {
	bone:      int,
	rotate:    []Rig_Key `json:",omitempty"`,
	translate: []Rig_Compiled_Vec_Key `json:",omitempty"`,
	scale:     []Rig_Compiled_Vec_Key `json:",omitempty"`,
}

// Rig_Compiled_Animation is one animation in a compiled rig.
Rig_Compiled_Animation :: struct {
	name:     string,
	duration: f64,
	loop:     bool,
	tracks:   []Rig_Compiled_Track,
	events:   []Rig_Event,
}

// Rig_Compiled is one compiled rig document.
//
// atlas is the pack atlas image path. It is for previews and human readers; the
// runtime does not load it. Every string and slice is owned by the caller and
// is freed with rig_compiled_destroy.
Rig_Compiled :: struct {
	version:    int,
	name:       string,
	atlas:      string,
	bones:      []Rig_Compiled_Bone,
	slots:      []Rig_Compiled_Slot,
	animations: []Rig_Compiled_Animation,
}

@(private)
_Rig_Context :: struct {
	file:      string,
	report:    ^Report,
	allocator: runtime.Allocator,
	err:       Rig_Error,
}

@(private)
_Rig_Compiled_Slot_Entry :: struct {
	slot:         Rig_Compiled_Slot,
	source_order: int,
	source_index: int,
}

@(private)
_rig_fail :: proc(ctx: ^_Rig_Context, kind: Rig_Error, field, message: string) -> bool {
	if ctx.err == .None {
		ctx.err = kind
	}
	if report_add_error(ctx.report, ctx.file, field, message) != .None {
		if ctx.err == .None {
			ctx.err = .Allocation_Failed
		}
	}
	return false
}

@(private)
_rig_field :: proc(prefix, member: string) -> string {
	if prefix == "" {
		return member
	}
	return strings.concatenate({prefix, ".", member}, context.temp_allocator)
}

@(private)
_rig_index_field :: proc(prefix: string, index: int) -> string {
	return fmt.aprintf("%s[%d]", prefix, index, allocator = context.temp_allocator)
}

@(private)
_rig_clone :: proc(ctx: ^_Rig_Context, text, field: string) -> (cloned: string, ok: bool) {
	result, clone_err := strings.clone(text, ctx.allocator)
	if clone_err != nil {
		return "", _rig_fail(ctx, .Allocation_Failed, field, "allocation failed")
	}
	return result, true
}

@(private)
_rig_check_fields :: proc(
	ctx: ^_Rig_Context,
	record: json.Object,
	field: string,
	allowed: []string,
) -> bool {
	keys, keys_err := make([]string, len(record), context.temp_allocator)
	if keys_err != nil {
		return _rig_fail(ctx, .Allocation_Failed, field, "allocation failed")
	}
	defer delete(keys, context.temp_allocator)
	index := 0
	for key in record {
		keys[index] = key
		index += 1
	}
	slice.stable_sort_by(keys, proc(left, right: string) -> bool {
		return left < right
	})
	for key in keys {
		known := false
		for name in allowed {
			if key == name {
				known = true
				break
			}
		}
		if !known {
			return _rig_fail(
				ctx,
				.Invalid_Field,
				_rig_field(field, key),
				fmt.tprintf("unknown field %q", key),
			)
		}
	}
	return true
}

@(private)
_rig_json_float :: proc(value: json.Value) -> (result: f64, ok: bool) {
	switch variant in value {
	case json.Integer:
		return f64(variant), true
	case json.Float:
		number := f64(variant)
		if !_geom_is_finite(number) {
			return 0, false
		}
		return number, true
	case json.Null, json.Boolean, json.String, json.Array, json.Object:
		return 0, false
	}
	return 0, false
}

@(private)
_rig_json_bool :: proc(value: json.Value) -> (result: bool, ok: bool) {
	boolean, boolean_ok := value.(json.Boolean)
	return bool(boolean), boolean_ok
}

@(private)
_rig_parse_vec2 :: proc(ctx: ^_Rig_Context, value: json.Value, field: string) -> (Vec2, bool) {
	array, array_ok := value.(json.Array)
	if !array_ok || len(array) != 2 {
		return {}, _rig_fail(ctx, .Invalid_Field, field, "value must hold two numbers")
	}
	result: Vec2
	for element, index in array {
		number, number_ok := _rig_json_float(element)
		if !number_ok {
			return {}, _rig_fail(ctx, .Invalid_Field, field, "value must hold two finite numbers")
		}
		if index == 0 {
			result.x = number
		} else {
			result.y = number
		}
	}
	return result, true
}

@(private)
_rig_parse_f64_field :: proc(
	ctx: ^_Rig_Context,
	record: json.Object,
	prefix, member: string,
	default: f64,
) -> (
	f64,
	bool,
) {
	value, found := record[member]
	if !found {
		return default, true
	}
	number, number_ok := _rig_json_float(value)
	if !number_ok {
		return 0, _rig_fail(
			ctx,
			.Invalid_Field,
			_rig_field(prefix, member),
			"field must be a finite number",
		)
	}
	return number, true
}

@(private)
_rig_parse_int_field :: proc(
	ctx: ^_Rig_Context,
	record: json.Object,
	prefix, member: string,
	default: int,
) -> (
	int,
	bool,
) {
	value, found := record[member]
	if !found {
		return default, true
	}
	number, number_ok := _asset_pack_json_int(value)
	if !number_ok {
		return 0, _rig_fail(
			ctx,
			.Invalid_Field,
			_rig_field(prefix, member),
			"field must be an integer",
		)
	}
	return number, true
}

@(private)
_rig_parse_vec2_field :: proc(
	ctx: ^_Rig_Context,
	record: json.Object,
	prefix, member: string,
	default: Vec2,
) -> (
	Vec2,
	bool,
) {
	value, found := record[member]
	if !found {
		return default, true
	}
	result, result_ok := _rig_parse_vec2(ctx, value, _rig_field(prefix, member))
	return result, result_ok
}

@(private)
_rig_parse_bool_field :: proc(
	ctx: ^_Rig_Context,
	record: json.Object,
	prefix, member: string,
	default: bool,
) -> (
	bool,
	bool,
) {
	value, found := record[member]
	if !found {
		return default, true
	}
	boolean, boolean_ok := _rig_json_bool(value)
	if !boolean_ok {
		return false, _rig_fail(
			ctx,
			.Invalid_Field,
			_rig_field(prefix, member),
			"field must be a boolean",
		)
	}
	return boolean, true
}

@(private)
_rig_parse_bones :: proc(
	ctx: ^_Rig_Context,
	value: json.Value,
) -> (
	bones: []Rig_Source_Bone,
	ok: bool,
) {
	array, array_ok := value.(json.Array)
	if !array_ok {
		return nil, _rig_fail(ctx, .Invalid_Field, "bones", "bones must be an array")
	}
	result, result_err := make([]Rig_Source_Bone, len(array), ctx.allocator)
	if result_err != nil {
		return nil, _rig_fail(ctx, .Allocation_Failed, "bones", "allocation failed")
	}
	for element, index in array {
		field := _rig_index_field("bones", index)
		record, record_ok := element.(json.Object)
		if !record_ok {
			_rig_free_bones(result[:index], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, _rig_fail(ctx, .Invalid_Field, field, "bone must be an object")
		}
		if !_rig_check_fields(
			ctx,
			record,
			field,
			[]string{"name", "parent", "offset", "rotation", "scale", "length"},
		) {
			_rig_free_bones(result[:index], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, false
		}
		name_value, name_found := record["name"]
		if !name_found {
			_rig_free_bones(result[:index], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, _rig_fail(
				ctx,
				.Missing_Field,
				_rig_field(field, "name"),
				"bone needs a name",
			)
		}
		name, name_ok := _asset_pack_json_string(name_value)
		if !name_ok || name == "" {
			_rig_free_bones(result[:index], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, _rig_fail(
				ctx,
				.Invalid_Field,
				_rig_field(field, "name"),
				"bone name must be a non-empty string",
			)
		}
		cloned_name, clone_ok := _rig_clone(ctx, name, _rig_field(field, "name"))
		if !clone_ok {
			_rig_free_bones(result[:index], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, false
		}
		result[index].name = cloned_name
		result[index].parent = -1
		result[index].scale = Vec2{1, 1}

		if parent_value, parent_found := record["parent"]; parent_found {
			parent, parent_ok := _asset_pack_json_string(parent_value)
			if !parent_ok {
				_rig_free_bones(result[:index + 1], ctx.allocator)
				delete(result, ctx.allocator)
				return nil, _rig_fail(
					ctx,
					.Invalid_Field,
					_rig_field(field, "parent"),
					"parent must be a string",
				)
			}
			cloned_parent, parent_clone_ok := _rig_clone(ctx, parent, _rig_field(field, "parent"))
			if !parent_clone_ok {
				_rig_free_bones(result[:index + 1], ctx.allocator)
				delete(result, ctx.allocator)
				return nil, false
			}
			result[index].parent_name = cloned_parent
		}

		offset, offset_ok := _rig_parse_vec2_field(ctx, record, field, "offset", Vec2{0, 0})
		if !offset_ok {
			_rig_free_bones(result[:index + 1], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, false
		}
		result[index].offset = offset
		rotation, rotation_ok := _rig_parse_f64_field(ctx, record, field, "rotation", 0)
		if !rotation_ok {
			_rig_free_bones(result[:index + 1], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, false
		}
		result[index].rotation = rotation
		scale, scale_ok := _rig_parse_vec2_field(ctx, record, field, "scale", Vec2{1, 1})
		if !scale_ok {
			_rig_free_bones(result[:index + 1], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, false
		}
		result[index].scale = scale
		length, length_ok := _rig_parse_f64_field(ctx, record, field, "length", 0)
		if !length_ok {
			_rig_free_bones(result[:index + 1], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, false
		}
		result[index].length = length
	}
	return result, true
}

@(private)
_rig_parse_slots :: proc(
	ctx: ^_Rig_Context,
	value: json.Value,
) -> (
	slots: []Rig_Source_Slot,
	ok: bool,
) {
	array, array_ok := value.(json.Array)
	if !array_ok {
		return nil, _rig_fail(ctx, .Invalid_Field, "slots", "slots must be an array")
	}
	result, result_err := make([]Rig_Source_Slot, len(array), ctx.allocator)
	if result_err != nil {
		return nil, _rig_fail(ctx, .Allocation_Failed, "slots", "allocation failed")
	}
	for element, index in array {
		field := _rig_index_field("slots", index)
		record, record_ok := element.(json.Object)
		if !record_ok {
			_rig_free_slots(result[:index], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, _rig_fail(ctx, .Invalid_Field, field, "slot must be an object")
		}
		if !_rig_check_fields(
			ctx,
			record,
			field,
			[]string{"part", "bone", "offset", "rotation", "scale", "z"},
		) {
			_rig_free_slots(result[:index], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, false
		}
		part_value, part_found := record["part"]
		if !part_found {
			_rig_free_slots(result[:index], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, _rig_fail(
				ctx,
				.Missing_Field,
				_rig_field(field, "part"),
				"slot needs a part",
			)
		}
		part, part_ok := _asset_pack_json_string(part_value)
		if !part_ok || part == "" {
			_rig_free_slots(result[:index], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, _rig_fail(
				ctx,
				.Invalid_Field,
				_rig_field(field, "part"),
				"slot part must be a non-empty string",
			)
		}
		bone_value, bone_found := record["bone"]
		if !bone_found {
			_rig_free_slots(result[:index], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, _rig_fail(
				ctx,
				.Missing_Field,
				_rig_field(field, "bone"),
				"slot needs a bone",
			)
		}
		bone_name, bone_ok := _asset_pack_json_string(bone_value)
		if !bone_ok || bone_name == "" {
			_rig_free_slots(result[:index], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, _rig_fail(
				ctx,
				.Invalid_Field,
				_rig_field(field, "bone"),
				"slot bone must be a non-empty string",
			)
		}
		cloned_part, part_clone_ok := _rig_clone(ctx, part, _rig_field(field, "part"))
		if !part_clone_ok {
			_rig_free_slots(result[:index], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, false
		}
		result[index].part = cloned_part
		cloned_bone, bone_clone_ok := _rig_clone(ctx, bone_name, _rig_field(field, "bone"))
		if !bone_clone_ok {
			_rig_free_slots(result[:index + 1], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, false
		}
		result[index].bone_name = cloned_bone
		result[index].bone = -1
		result[index].source_order = index
		result[index].scale = Vec2{1, 1}

		offset, offset_ok := _rig_parse_vec2_field(ctx, record, field, "offset", Vec2{0, 0})
		if !offset_ok {
			_rig_free_slots(result[:index + 1], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, false
		}
		result[index].offset = offset
		rotation, rotation_ok := _rig_parse_f64_field(ctx, record, field, "rotation", 0)
		if !rotation_ok {
			_rig_free_slots(result[:index + 1], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, false
		}
		result[index].rotation = rotation
		scale, scale_ok := _rig_parse_vec2_field(ctx, record, field, "scale", Vec2{1, 1})
		if !scale_ok {
			_rig_free_slots(result[:index + 1], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, false
		}
		result[index].scale = scale
		z, z_ok := _rig_parse_int_field(ctx, record, field, "z", 0)
		if !z_ok {
			_rig_free_slots(result[:index + 1], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, false
		}
		result[index].z = z
	}
	return result, true
}

@(private)
_rig_parse_rotate_keys :: proc(
	ctx: ^_Rig_Context,
	value: json.Value,
	field: string,
	duration: f64,
) -> (
	keys: []Rig_Key,
	ok: bool,
) {
	array, array_ok := value.(json.Array)
	if !array_ok {
		return nil, _rig_fail(ctx, .Invalid_Field, field, "channel must be an array")
	}
	result, result_err := make([]Rig_Key, len(array), ctx.allocator)
	if result_err != nil {
		return nil, _rig_fail(ctx, .Allocation_Failed, field, "allocation failed")
	}
	for element, index in array {
		key_field := _rig_index_field(field, index)
		record, record_ok := element.(json.Object)
		if !record_ok {
			delete(result, ctx.allocator)
			return nil, _rig_fail(ctx, .Invalid_Field, key_field, "key must be an object")
		}
		if !_rig_check_fields(ctx, record, key_field, []string{"time", "value"}) {
			delete(result, ctx.allocator)
			return nil, false
		}
		time_value, time_found := record["time"]
		if !time_found {
			delete(result, ctx.allocator)
			return nil, _rig_fail(
				ctx,
				.Missing_Field,
				_rig_field(key_field, "time"),
				"key needs a time",
			)
		}
		time_number, time_ok := _rig_json_float(time_value)
		if !time_ok {
			delete(result, ctx.allocator)
			return nil, _rig_fail(
				ctx,
				.Invalid_Field,
				_rig_field(key_field, "time"),
				"key time must be a finite number",
			)
		}
		if time_number < 0 || time_number > duration {
			delete(result, ctx.allocator)
			return nil, _rig_fail(
				ctx,
				.Invalid_Time,
				_rig_field(key_field, "time"),
				"key time must be inside the animation duration",
			)
		}
		value_value, value_found := record["value"]
		if !value_found {
			delete(result, ctx.allocator)
			return nil, _rig_fail(
				ctx,
				.Missing_Field,
				_rig_field(key_field, "value"),
				"key needs a value",
			)
		}
		number, number_ok := _rig_json_float(value_value)
		if !number_ok {
			delete(result, ctx.allocator)
			return nil, _rig_fail(
				ctx,
				.Invalid_Field,
				_rig_field(key_field, "value"),
				"key value must be a finite number",
			)
		}
		result[index] = Rig_Key {
			time  = time_number,
			value = number,
		}
	}
	slice.stable_sort_by(result, proc(left, right: Rig_Key) -> bool {
		return left.time < right.time
	})
	for index in 1 ..< len(result) {
		if result[index].time == result[index - 1].time {
			delete(result, ctx.allocator)
			return nil, _rig_fail(
				ctx,
				.Duplicate_Key,
				field,
				"track has two keys at the same time",
			)
		}
	}
	return result, true
}

@(private)
_rig_parse_vec_keys :: proc(
	ctx: ^_Rig_Context,
	value: json.Value,
	field: string,
	duration: f64,
) -> (
	keys: []Rig_Vec_Key,
	ok: bool,
) {
	array, array_ok := value.(json.Array)
	if !array_ok {
		return nil, _rig_fail(ctx, .Invalid_Field, field, "channel must be an array")
	}
	result, result_err := make([]Rig_Vec_Key, len(array), ctx.allocator)
	if result_err != nil {
		return nil, _rig_fail(ctx, .Allocation_Failed, field, "allocation failed")
	}
	for element, index in array {
		key_field := _rig_index_field(field, index)
		record, record_ok := element.(json.Object)
		if !record_ok {
			delete(result, ctx.allocator)
			return nil, _rig_fail(ctx, .Invalid_Field, key_field, "key must be an object")
		}
		if !_rig_check_fields(ctx, record, key_field, []string{"time", "value"}) {
			delete(result, ctx.allocator)
			return nil, false
		}
		time_value, time_found := record["time"]
		if !time_found {
			delete(result, ctx.allocator)
			return nil, _rig_fail(
				ctx,
				.Missing_Field,
				_rig_field(key_field, "time"),
				"key needs a time",
			)
		}
		time_number, time_ok := _rig_json_float(time_value)
		if !time_ok {
			delete(result, ctx.allocator)
			return nil, _rig_fail(
				ctx,
				.Invalid_Field,
				_rig_field(key_field, "time"),
				"key time must be a finite number",
			)
		}
		if time_number < 0 || time_number > duration {
			delete(result, ctx.allocator)
			return nil, _rig_fail(
				ctx,
				.Invalid_Time,
				_rig_field(key_field, "time"),
				"key time must be inside the animation duration",
			)
		}
		value_value, value_found := record["value"]
		if !value_found {
			delete(result, ctx.allocator)
			return nil, _rig_fail(
				ctx,
				.Missing_Field,
				_rig_field(key_field, "value"),
				"key needs a value",
			)
		}
		vector, vector_ok := _rig_parse_vec2(ctx, value_value, _rig_field(key_field, "value"))
		if !vector_ok {
			delete(result, ctx.allocator)
			return nil, false
		}
		result[index] = Rig_Vec_Key {
			time  = time_number,
			value = vector,
		}
	}
	slice.stable_sort_by(result, proc(left, right: Rig_Vec_Key) -> bool {
		return left.time < right.time
	})
	for index in 1 ..< len(result) {
		if result[index].time == result[index - 1].time {
			delete(result, ctx.allocator)
			return nil, _rig_fail(
				ctx,
				.Duplicate_Key,
				field,
				"track has two keys at the same time",
			)
		}
	}
	return result, true
}

@(private)
_rig_parse_track :: proc(
	ctx: ^_Rig_Context,
	bone_name: string,
	value: json.Value,
	field: string,
	duration: f64,
) -> (
	track: Rig_Source_Track,
	ok: bool,
) {
	record, record_ok := value.(json.Object)
	if !record_ok {
		return {}, _rig_fail(ctx, .Invalid_Field, field, "track must be an object")
	}
	if !_rig_check_fields(ctx, record, field, []string{"rotate", "translate", "scale"}) {
		return {}, false
	}
	cloned_name, clone_ok := _rig_clone(ctx, bone_name, field)
	if !clone_ok {
		return {}, false
	}
	track.bone_name = cloned_name
	track.bone = -1

	if rotate_value, rotate_found := record["rotate"]; rotate_found {
		rotate, rotate_ok := _rig_parse_rotate_keys(
			ctx,
			rotate_value,
			_rig_field(field, "rotate"),
			duration,
		)
		if !rotate_ok {
			_rig_source_track_destroy(&track, ctx.allocator)
			return {}, false
		}
		track.rotate = rotate
	}
	if translate_value, translate_found := record["translate"]; translate_found {
		translate, translate_ok := _rig_parse_vec_keys(
			ctx,
			translate_value,
			_rig_field(field, "translate"),
			duration,
		)
		if !translate_ok {
			_rig_source_track_destroy(&track, ctx.allocator)
			return {}, false
		}
		track.translate = translate
	}
	if scale_value, scale_found := record["scale"]; scale_found {
		scale, scale_ok := _rig_parse_vec_keys(
			ctx,
			scale_value,
			_rig_field(field, "scale"),
			duration,
		)
		if !scale_ok {
			_rig_source_track_destroy(&track, ctx.allocator)
			return {}, false
		}
		track.scale = scale
	}
	if len(track.rotate) == 0 && len(track.translate) == 0 && len(track.scale) == 0 {
		_rig_source_track_destroy(&track, ctx.allocator)
		return {}, _rig_fail(ctx, .Invalid_Field, field, "track must have at least one key in one channel")
	}
	return track, true
}

@(private)
_rig_parse_events :: proc(
	ctx: ^_Rig_Context,
	value: json.Value,
	field: string,
	duration: f64,
) -> (
	events: []Rig_Event,
	ok: bool,
) {
	array, array_ok := value.(json.Array)
	if !array_ok {
		return nil, _rig_fail(ctx, .Invalid_Field, field, "events must be an array")
	}
	result, result_err := make([]Rig_Event, len(array), ctx.allocator)
	if result_err != nil {
		return nil, _rig_fail(ctx, .Allocation_Failed, field, "allocation failed")
	}
	for element, index in array {
		event_field := _rig_index_field(field, index)
		record, record_ok := element.(json.Object)
		if !record_ok {
			_rig_free_events(result[:index], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, _rig_fail(ctx, .Invalid_Field, event_field, "event must be an object")
		}
		if !_rig_check_fields(ctx, record, event_field, []string{"time", "name"}) {
			_rig_free_events(result[:index], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, false
		}
		time_value, time_found := record["time"]
		if !time_found {
			_rig_free_events(result[:index], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, _rig_fail(
				ctx,
				.Missing_Field,
				_rig_field(event_field, "time"),
				"event needs a time",
			)
		}
		time_number, time_ok := _rig_json_float(time_value)
		if !time_ok {
			_rig_free_events(result[:index], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, _rig_fail(
				ctx,
				.Invalid_Field,
				_rig_field(event_field, "time"),
				"event time must be a finite number",
			)
		}
		if time_number < 0 || time_number > duration {
			_rig_free_events(result[:index], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, _rig_fail(
				ctx,
				.Invalid_Event,
				_rig_field(event_field, "time"),
				"event time must be inside the animation duration",
			)
		}
		name_value, name_found := record["name"]
		if !name_found {
			_rig_free_events(result[:index], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, _rig_fail(
				ctx,
				.Missing_Field,
				_rig_field(event_field, "name"),
				"event needs a name",
			)
		}
		name, name_ok := _asset_pack_json_string(name_value)
		if !name_ok || name == "" {
			_rig_free_events(result[:index], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, _rig_fail(
				ctx,
				.Invalid_Field,
				_rig_field(event_field, "name"),
				"event name must be a non-empty string",
			)
		}
		cloned_name, clone_ok := _rig_clone(ctx, name, _rig_field(event_field, "name"))
		if !clone_ok {
			_rig_free_events(result[:index], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, false
		}
		result[index] = Rig_Event {
			time = time_number,
			name = cloned_name,
		}
	}
	slice.stable_sort_by(result, proc(left, right: Rig_Event) -> bool {
		if left.time != right.time {
			return left.time < right.time
		}
		return left.name < right.name
	})
	for index in 1 ..< len(result) {
		if result[index].time == result[index - 1].time &&
		   result[index].name == result[index - 1].name {
			_rig_free_events(result, ctx.allocator)
			delete(result, ctx.allocator)
			return nil, _rig_fail(ctx, .Duplicate_Name, field, "event appears more than once")
		}
	}
	return result, true
}

@(private)
_rig_parse_animation :: proc(
	ctx: ^_Rig_Context,
	name: string,
	value: json.Value,
	field: string,
) -> (
	animation: Rig_Source_Animation,
	ok: bool,
) {
	record, record_ok := value.(json.Object)
	if !record_ok {
		return {}, _rig_fail(ctx, .Invalid_Field, field, "animation must be an object")
	}
	if !_rig_check_fields(ctx, record, field, []string{"duration", "loop", "tracks", "events"}) {
		return {}, false
	}
	duration_value, duration_found := record["duration"]
	if !duration_found {
		return {}, _rig_fail(ctx, .Missing_Field, _rig_field(field, "duration"), "animation needs a duration")
	}
	duration, duration_ok := _rig_json_float(duration_value)
	if !duration_ok || duration <= 0 {
		return {}, _rig_fail(ctx, .Invalid_Field, _rig_field(field, "duration"), "duration must be a finite number greater than zero")
	}
	loop, loop_ok := _rig_parse_bool_field(ctx, record, field, "loop", false)
	if !loop_ok {
		return {}, false
	}
	cloned_name, clone_ok := _rig_clone(ctx, name, field)
	if !clone_ok {
		return {}, false
	}
	animation.name = cloned_name
	animation.duration = duration
	animation.loop = loop

	if tracks_value, tracks_found := record["tracks"]; tracks_found {
		tracks_record, tracks_ok := tracks_value.(json.Object)
		if !tracks_ok {
			_rig_source_animation_destroy(&animation, ctx.allocator)
			return {}, _rig_fail(ctx, .Invalid_Field, _rig_field(field, "tracks"), "tracks must be an object")
		}
		keys, keys_err := make([]string, len(tracks_record), context.temp_allocator)
		if keys_err != nil {
			_rig_source_animation_destroy(&animation, ctx.allocator)
			return {}, _rig_fail(ctx, .Allocation_Failed, field, "allocation failed")
		}
		defer delete(keys, context.temp_allocator)
		index := 0
		for key in tracks_record {
			keys[index] = key
			index += 1
		}
		slice.stable_sort_by(keys, proc(left, right: string) -> bool {
			return left < right
		})
		tracks, tracks_make_err := make([]Rig_Source_Track, len(keys), ctx.allocator)
		if tracks_make_err != nil {
			_rig_source_animation_destroy(&animation, ctx.allocator)
			return {}, _rig_fail(ctx, .Allocation_Failed, field, "allocation failed")
		}
		animation.tracks = tracks
		for bone_name, track_index in keys {
			track_field := _rig_field(_rig_field(field, "tracks"), bone_name)
			track, track_ok := _rig_parse_track(
				ctx,
				bone_name,
				tracks_record[bone_name],
				track_field,
				duration,
			)
			if !track_ok {
				_rig_source_animation_destroy(&animation, ctx.allocator)
				return {}, false
			}
			animation.tracks[track_index] = track
		}
	}

	if events_value, events_found := record["events"]; events_found {
		events, events_ok := _rig_parse_events(
			ctx,
			events_value,
			_rig_field(field, "events"),
			duration,
		)
		if !events_ok {
			_rig_source_animation_destroy(&animation, ctx.allocator)
			return {}, false
		}
		animation.events = events
	}
	return animation, true
}

@(private)
_rig_parse_animations :: proc(
	ctx: ^_Rig_Context,
	value: json.Value,
) -> (
	animations: []Rig_Source_Animation,
	ok: bool,
) {
	record, record_ok := value.(json.Object)
	if !record_ok {
		return nil, _rig_fail(ctx, .Invalid_Field, "animations", "animations must be an object")
	}
	keys, keys_err := make([]string, len(record), context.temp_allocator)
	if keys_err != nil {
		return nil, _rig_fail(ctx, .Allocation_Failed, "animations", "allocation failed")
	}
	defer delete(keys, context.temp_allocator)
	index := 0
	for key in record {
		keys[index] = key
		index += 1
	}
	slice.stable_sort_by(keys, proc(left, right: string) -> bool {
		return left < right
	})
	result, result_err := make([]Rig_Source_Animation, len(keys), ctx.allocator)
	if result_err != nil {
		return nil, _rig_fail(ctx, .Allocation_Failed, "animations", "allocation failed")
	}
	for name, animation_index in keys {
		if name == "" {
			_rig_free_animations(result[:animation_index], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, _rig_fail(
				ctx,
				.Invalid_Field,
				_rig_field("animations", name),
				"animation name must be a non-empty string",
			)
		}
		animation, animation_ok := _rig_parse_animation(
			ctx,
			name,
			record[name],
			_rig_field("animations", name),
		)
		if !animation_ok {
			_rig_free_animations(result[:animation_index], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, false
		}
		result[animation_index] = animation
	}
	return result, true
}

// rig_parse_json parses a .rig.json source document.
//
// The caller owns the source and the report, and frees them with
// rig_source_destroy and report_destroy. file names the document in
// diagnostics.
rig_parse_json :: proc(
	data: []byte,
	file: string,
	allocator := context.allocator,
) -> (
	rig: Rig_Source,
	report: Report,
	err: Rig_Error,
) {
	report = report_init(allocator)
	rig, err = _rig_parse_json_into(data, file, &report, allocator)
	return rig, report, err
}

@(private)
_rig_parse_json_into :: proc(
	data: []byte,
	file: string,
	report: ^Report,
	allocator: runtime.Allocator,
) -> (
	rig: Rig_Source,
	err: Rig_Error,
) {
	ctx := _Rig_Context {
		file      = file,
		report    = report,
		allocator = allocator,
	}
	parsed: Rig_Source
	defer if err != .None {
		rig_source_destroy(&parsed, allocator)
	}

	if _asset_pack_is_null_root(data) {
		_rig_fail(&ctx, .Invalid_JSON, "", "rig document is null")
		err = ctx.err
		return {}, err
	}
	if duplicate, duplicate_found := _rig_json_duplicate_key(data, allocator); duplicate_found {
		_rig_fail(
			&ctx,
			.Duplicate_Name,
			duplicate,
			fmt.tprintf("key %q appears more than once", duplicate),
		)
		delete(duplicate, allocator)
		err = ctx.err
		return {}, err
	}
	fields: map[string]json.Value
	unmarshal_err := json.unmarshal(data, &fields, allocator = allocator)
	defer json.destroy_value(json.Object(fields), allocator)
	if unmarshal_err != nil {
		_rig_fail(&ctx, .Invalid_JSON, "", "rig document is not valid JSON")
		err = ctx.err
		return {}, err
	}
	if !_rig_check_fields(
		&ctx,
		json.Object(fields),
		"",
		[]string{"version", "name", "art", "output", "bones", "slots", "animations"},
	) {
		err = ctx.err
		return {}, err
	}

	version_value, version_found := fields["version"]
	if !version_found {
		_rig_fail(&ctx, .Missing_Field, "version", "rig needs a version")
		err = ctx.err
		return {}, err
	}
	version, version_ok := _asset_pack_json_int(version_value)
	if !version_ok {
		_rig_fail(&ctx, .Invalid_Field, "version", "version must be an integer")
		err = ctx.err
		return {}, err
	}
	if version != RIG_SCHEMA_VERSION {
		_rig_fail(&ctx, .Unsupported_Version, "version", "unsupported rig schema version")
		err = ctx.err
		return {}, err
	}
	parsed.version = version

	name_value, name_found := fields["name"]
	if !name_found {
		_rig_fail(&ctx, .Missing_Field, "name", "rig needs a name")
		err = ctx.err
		return {}, err
	}
	name, name_ok := _asset_pack_json_string(name_value)
	if !name_ok || name == "" {
		_rig_fail(&ctx, .Invalid_Field, "name", "rig name must be a non-empty string")
		err = ctx.err
		return {}, err
	}
	name_ok_clone: bool
	parsed.name, name_ok_clone = _rig_clone(&ctx, name, "name")
	if !name_ok_clone {
		err = ctx.err
		return {}, err
	}

	art_value, art_found := fields["art"]
	if !art_found {
		_rig_fail(&ctx, .Missing_Field, "art", "rig needs an art sheet path")
		err = ctx.err
		return {}, err
	}
	art, art_ok := _asset_pack_json_string(art_value)
	if !art_ok || art == "" || !vector_path_is_pack_relative(art) {
		_rig_fail(&ctx, .Invalid_Field, "art", "art must be a pack-relative sheet path")
		err = ctx.err
		return {}, err
	}
	art_ok_clone: bool
	parsed.art, art_ok_clone = _rig_clone(&ctx, art, "art")
	if !art_ok_clone {
		err = ctx.err
		return {}, err
	}

	output_value, output_found := fields["output"]
	if !output_found {
		_rig_fail(&ctx, .Missing_Field, "output", "rig needs an output path")
		err = ctx.err
		return {}, err
	}
	output, output_ok := _asset_pack_json_string(output_value)
	if !output_ok ||
	   output == "" ||
	   !vector_path_is_pack_relative(output) ||
	   !strings.has_suffix(output, ".json") {
		_rig_fail(
			&ctx,
			.Invalid_Field,
			"output",
			"output must be a pack-relative path that ends in .json",
		)
		err = ctx.err
		return {}, err
	}
	output_ok_clone: bool
	parsed.output, output_ok_clone = _rig_clone(&ctx, output, "output")
	if !output_ok_clone {
		err = ctx.err
		return {}, err
	}

	bones_value, bones_found := fields["bones"]
	if !bones_found {
		_rig_fail(&ctx, .Missing_Field, "bones", "rig needs a bones array")
		err = ctx.err
		return {}, err
	}
	bones_ok: bool
	parsed.bones, bones_ok = _rig_parse_bones(&ctx, bones_value)
	if !bones_ok {
		err = ctx.err
		return {}, err
	}
	if !_rig_check_bone_names(&ctx, parsed.bones) {
		err = ctx.err
		return {}, err
	}
	if !_rig_resolve_bones(&ctx, parsed.bones) {
		err = ctx.err
		return {}, err
	}
	if !_rig_check_parent_cycles(&ctx, parsed.bones) {
		err = ctx.err
		return {}, err
	}

	if slots_value, slots_found := fields["slots"]; slots_found {
		slots_ok: bool
		parsed.slots, slots_ok = _rig_parse_slots(&ctx, slots_value)
		if !slots_ok {
			err = ctx.err
			return {}, err
		}
	}
	if !_rig_check_slot_parts(&ctx, parsed.slots) {
		err = ctx.err
		return {}, err
	}
	if !_rig_resolve_slots(&ctx, parsed.bones, parsed.slots) {
		err = ctx.err
		return {}, err
	}

	if animations_value, animations_found := fields["animations"]; animations_found {
		animations_ok: bool
		parsed.animations, animations_ok = _rig_parse_animations(&ctx, animations_value)
		if !animations_ok {
			err = ctx.err
			return {}, err
		}
	}
	if !_rig_resolve_tracks(&ctx, parsed.bones, parsed.animations) {
		err = ctx.err
		return {}, err
	}

	err = .None
	return parsed, err
}

@(private)
_rig_check_bone_names :: proc(ctx: ^_Rig_Context, bones: []Rig_Source_Bone) -> bool {
	names, names_err := make(map[string]bool, len(bones), ctx.allocator)
	if names_err != nil {
		return _rig_fail(ctx, .Allocation_Failed, "bones", "allocation failed")
	}
	defer delete(names)
	for bone in bones {
		if names[bone.name] {
			return _rig_fail(
				ctx,
				.Duplicate_Name,
				"bones",
				fmt.tprintf("bone name %q appears more than once", bone.name),
			)
		}
		names[bone.name] = true
	}
	return true
}

@(private)
_rig_check_slot_parts :: proc(ctx: ^_Rig_Context, slots: []Rig_Source_Slot) -> bool {
	parts, parts_err := make(map[string]bool, len(slots), ctx.allocator)
	if parts_err != nil {
		return _rig_fail(ctx, .Allocation_Failed, "slots", "allocation failed")
	}
	defer delete(parts)
	for slot in slots {
		if parts[slot.part] {
			return _rig_fail(
				ctx,
				.Duplicate_Name,
				"slots",
				fmt.tprintf("slot part %q appears more than once", slot.part),
			)
		}
		parts[slot.part] = true
	}
	return true
}

@(private)
_rig_resolve_bones :: proc(ctx: ^_Rig_Context, bones: []Rig_Source_Bone) -> bool {
	by_name, by_name_err := make(map[string]int, len(bones), ctx.allocator)
	if by_name_err != nil {
		return _rig_fail(ctx, .Allocation_Failed, "bones", "allocation failed")
	}
	defer delete(by_name)
	for bone, index in bones {
		by_name[bone.name] = index
	}
	for &bone, index in bones {
		if bone.parent_name == "" {
			bone.parent = -1
			continue
		}
		parent, parent_found := by_name[bone.parent_name]
		if !parent_found {
			return _rig_fail(
				ctx,
				.Missing_Bone,
				_rig_field(_rig_index_field("bones", index), "parent"),
				fmt.tprintf("parent bone %q does not exist", bone.parent_name),
			)
		}
		bone.parent = parent
	}
	return true
}

@(private)
_rig_check_parent_cycles :: proc(ctx: ^_Rig_Context, bones: []Rig_Source_Bone) -> bool {
	for index in 0 ..< len(bones) {
		current := index
		steps := 0
		for current != -1 {
			if steps > len(bones) {
				return _rig_fail(
					ctx,
					.Parent_Cycle,
					_rig_field(_rig_index_field("bones", index), "parent"),
					"bone parent chain contains a cycle",
				)
			}
			current = bones[current].parent
			steps += 1
		}
	}
	return true
}

@(private)
_rig_resolve_slots :: proc(
	ctx: ^_Rig_Context,
	bones: []Rig_Source_Bone,
	slots: []Rig_Source_Slot,
) -> bool {
	by_name, by_name_err := make(map[string]int, len(bones), ctx.allocator)
	if by_name_err != nil {
		return _rig_fail(ctx, .Allocation_Failed, "slots", "allocation failed")
	}
	defer delete(by_name)
	for bone, index in bones {
		by_name[bone.name] = index
	}
	for &slot, index in slots {
		bone, bone_found := by_name[slot.bone_name]
		if !bone_found {
			return _rig_fail(
				ctx,
				.Missing_Bone,
				_rig_field(_rig_index_field("slots", index), "bone"),
				fmt.tprintf("slot bone %q does not exist", slot.bone_name),
			)
		}
		slot.bone = bone
	}
	return true
}

@(private)
_rig_resolve_tracks :: proc(
	ctx: ^_Rig_Context,
	bones: []Rig_Source_Bone,
	animations: []Rig_Source_Animation,
) -> bool {
	by_name, by_name_err := make(map[string]int, len(bones), ctx.allocator)
	if by_name_err != nil {
		return _rig_fail(ctx, .Allocation_Failed, "animations", "allocation failed")
	}
	defer delete(by_name)
	for bone, index in bones {
		by_name[bone.name] = index
	}
	for animation in animations {
		for &track, index in animation.tracks {
			bone, bone_found := by_name[track.bone_name]
			if !bone_found {
				return _rig_fail(
					ctx,
					.Missing_Bone,
					_rig_field(
						_rig_field(
							_rig_field("animations", animation.name),
							_rig_index_field("tracks", index),
						),
						"bone",
					),
					fmt.tprintf("track bone %q does not exist", track.bone_name),
				)
			}
			track.bone = bone
		}
	}
	return true
}

// _rig_json_duplicate_key returns the first JSON object key that appears more
// than once.
//
// The scope stack is indexed in place. Reading a map value into a local copy
// would leave the stored map length at zero, so a large object would never
// grow and the insert would fail. The caller frees a returned name with the
// same allocator.
@(private)
_rig_json_duplicate_key :: proc(
	data: []byte,
	allocator: runtime.Allocator,
) -> (
	name: string,
	found: bool,
) {
	tokenizer := json.make_tokenizer(string(data))
	scopes: [dynamic]map[string]bool
	defer {
		for scope in scopes {
			delete(scope)
		}
		delete(scopes)
	}
	pending := false
	pending_key := ""
	for {
		token, token_err := json.get_token(&tokenizer)
		if token_err != nil || token.kind == .EOF {
			break
		}
		if pending {
			pending = false
			if token.kind == .Colon && len(scopes) > 0 {
				index := len(scopes) - 1
				if scopes[index][pending_key] {
					cloned, clone_err := strings.clone(pending_key, allocator)
					if clone_err != nil {
						return "", false
					}
					return cloned, true
				}
				scopes[index][pending_key] = true
			}
		}
		switch token.kind {
		case .Open_Brace:
			scope, scope_err := make(map[string]bool, 8, allocator)
			if scope_err != nil {
				return "", false
			}
			_, append_err := append(&scopes, scope)
			if append_err != nil {
				delete(scope)
				return "", false
			}
		case .Close_Brace:
			if len(scopes) > 0 {
				delete(scopes[len(scopes) - 1])
				resize(&scopes, len(scopes) - 1)
			}
		case .String:
			key, key_err := json.unquote_string(token, .JSON, context.temp_allocator)
			if key_err != nil {
				continue
			}
			pending = true
			pending_key = key
		case .Null,
		     .False,
		     .True,
		     .Infinity,
		     .NaN,
		     .Ident,
		     .Integer,
		     .Float,
		     .Colon,
		     .Comma,
		     .Open_Bracket,
		     .Close_Bracket,
		     .Invalid,
		     .EOF:
		}
	}
	return "", false
}

// rig_compile resolves a parsed rig against atlas tiles.
//
// atlas is the pack atlas image path. tiles must hold one entry for every slot
// part. Bones keep source order. Slots are sorted by z then source order, tracks
// by bone index, keys by time, animations by name, and events by time then name.
// The caller owns the result and frees it with rig_compiled_destroy. The report
// receives compile errors.
rig_compile :: proc(
	rig: ^Rig_Source,
	atlas: string,
	tiles: []Rig_Atlas_Tile,
	file: string,
	report: ^Report,
	allocator := context.allocator,
) -> (
	compiled: Rig_Compiled,
	err: Rig_Error,
) {
	ctx := _Rig_Context {
		file      = file,
		report    = report,
		allocator = allocator,
	}
	result := Rig_Compiled {
		version = RIG_SCHEMA_VERSION,
	}
	defer if err != .None {
		rig_compiled_destroy(&result, allocator)
	}
	if rig == nil {
		_rig_fail(&ctx, .Invalid_Field, "", "rig compile needs a source rig")
		return {}, ctx.err
	}

	name_ok_clone: bool
	result.name, name_ok_clone = _rig_clone(&ctx, rig.name, "name")
	if !name_ok_clone {
		err = ctx.err
		return {}, err
	}
	atlas_ok_clone: bool
	result.atlas, atlas_ok_clone = _rig_clone(&ctx, atlas, "atlas")
	if !atlas_ok_clone {
		err = ctx.err
		return {}, err
	}

	bones, bones_err := make([]Rig_Compiled_Bone, len(rig.bones), allocator)
	if bones_err != nil {
		_rig_fail(&ctx, .Allocation_Failed, "bones", "allocation failed")
		return {}, ctx.err
	}
	result.bones = bones
	for &bone, index in rig.bones {
		result.bones[index] = Rig_Compiled_Bone {
			parent   = bone.parent,
			offset   = [2]f64{bone.offset.x, bone.offset.y},
			rotation = bone.rotation,
			scale    = [2]f64{bone.scale.x, bone.scale.y},
			length   = bone.length,
		}
		bone_name_ok: bool
		result.bones[index].name, bone_name_ok = _rig_clone(
			&ctx,
			bone.name,
			_rig_field(_rig_index_field("bones", index), "name"),
		)
		if !bone_name_ok {
			err = ctx.err
			return {}, err
		}
	}

	tile_by_part, tile_map_err := make(map[string]Rig_Atlas_Tile, len(tiles), allocator)
	if tile_map_err != nil {
		_rig_fail(&ctx, .Allocation_Failed, "slots", "allocation failed")
		return {}, ctx.err
	}
	defer delete(tile_by_part)
	for tile in tiles {
		tile_by_part[tile.part] = tile
	}

	entries, entries_err := make([]_Rig_Compiled_Slot_Entry, len(rig.slots), allocator)
	if entries_err != nil {
		_rig_fail(&ctx, .Allocation_Failed, "slots", "allocation failed")
		return {}, ctx.err
	}
	defer delete(entries, allocator)
	for slot, index in rig.slots {
		tile, tile_found := tile_by_part[slot.part]
		if !tile_found {
			_rig_fail(
				&ctx,
				.Missing_Part,
				_rig_field(_rig_index_field("slots", index), "part"),
				fmt.tprintf("slot part %q is not in the atlas", slot.part),
			)
			return {}, ctx.err
		}
		entries[index] = _Rig_Compiled_Slot_Entry {
			source_order = slot.source_order,
			source_index = index,
			slot = Rig_Compiled_Slot {
				part = slot.part,
				bone = slot.bone,
				offset = [2]f64{slot.offset.x, slot.offset.y},
				rotation = slot.rotation,
				scale = [2]f64{slot.scale.x, slot.scale.y},
				z = slot.z,
				tile = Rig_Tile{source = tile.source, origin = tile.origin},
			},
		}
	}
	slice.stable_sort_by(entries, proc(left, right: _Rig_Compiled_Slot_Entry) -> bool {
		if left.slot.z != right.slot.z {
			return left.slot.z < right.slot.z
		}
		return left.source_order < right.source_order
	})
	slots, slots_err := make([]Rig_Compiled_Slot, len(entries), allocator)
	if slots_err != nil {
		_rig_fail(&ctx, .Allocation_Failed, "slots", "allocation failed")
		return {}, ctx.err
	}
	result.slots = slots
	for entry, index in entries {
		result.slots[index] = entry.slot
		result.slots[index].part = ""
		part_ok_clone: bool
		result.slots[index].part, part_ok_clone = _rig_clone(
			&ctx,
			entry.slot.part,
			_rig_field(_rig_index_field("slots", entry.source_index), "part"),
		)
		if !part_ok_clone {
			err = ctx.err
			return {}, err
		}
	}

	animation_order, order_err := make([]int, len(rig.animations), context.temp_allocator)
	if order_err != nil {
		_rig_fail(&ctx, .Allocation_Failed, "animations", "allocation failed")
		return {}, ctx.err
	}
	defer delete(animation_order, context.temp_allocator)
	for index in 0 ..< len(rig.animations) {
		animation_order[index] = index
	}
	for index in 1 ..< len(animation_order) {
		value := animation_order[index]
		position := index
		for position > 0 &&
		    rig.animations[animation_order[position - 1]].name > rig.animations[value].name {
			animation_order[position] = animation_order[position - 1]
			position -= 1
		}
		animation_order[position] = value
	}
	animations, animations_err := make([]Rig_Compiled_Animation, len(rig.animations), allocator)
	if animations_err != nil {
		_rig_fail(&ctx, .Allocation_Failed, "animations", "allocation failed")
		return {}, ctx.err
	}
	result.animations = animations
	for source_index, animation_index in animation_order {
		source := rig.animations[source_index]
		field := _rig_field("animations", source.name)
		animation := Rig_Compiled_Animation {
			duration = source.duration,
			loop     = source.loop,
		}
		animation_name_ok: bool
		animation.name, animation_name_ok = _rig_clone(&ctx, source.name, field)
		if !animation_name_ok {
			err = ctx.err
			return {}, err
		}
		track_order, track_order_err := make([]int, len(source.tracks), context.temp_allocator)
		if track_order_err != nil {
			_rig_fail(&ctx, .Allocation_Failed, field, "allocation failed")
			_rig_compiled_animation_destroy(&animation, allocator)
			return {}, ctx.err
		}
		for index in 0 ..< len(source.tracks) {
			track_order[index] = index
		}
		for index in 1 ..< len(track_order) {
			value := track_order[index]
			position := index
			for position > 0 &&
			    source.tracks[track_order[position - 1]].bone > source.tracks[value].bone {
				track_order[position] = track_order[position - 1]
				position -= 1
			}
			track_order[position] = value
		}
		tracks, tracks_err := make([]Rig_Compiled_Track, len(source.tracks), allocator)
		if tracks_err != nil {
			delete(track_order, context.temp_allocator)
			_rig_fail(&ctx, .Allocation_Failed, field, "allocation failed")
			_rig_compiled_animation_destroy(&animation, allocator)
			return {}, ctx.err
		}
		animation.tracks = tracks
		for track_source_index, track_index in track_order {
			track_source := source.tracks[track_source_index]
			track := Rig_Compiled_Track {
				bone = track_source.bone,
			}
			track.rotate, err = _rig_compile_rotate_keys(
				&ctx,
				track_source.rotate,
				_rig_field(_rig_field(field, "tracks"), track_source.bone_name),
				allocator,
			)
			if err != .None {
				delete(track_order, context.temp_allocator)
				_rig_compiled_animation_destroy(&animation, allocator)
				return {}, err
			}
			track.translate, err = _rig_compile_vec_keys(
				&ctx,
				track_source.translate,
				_rig_field(_rig_field(field, "tracks"), track_source.bone_name),
				allocator,
			)
			if err != .None {
				delete(track.rotate, allocator)
				delete(track_order, context.temp_allocator)
				_rig_compiled_animation_destroy(&animation, allocator)
				return {}, err
			}
			track.scale, err = _rig_compile_vec_keys(
				&ctx,
				track_source.scale,
				_rig_field(_rig_field(field, "tracks"), track_source.bone_name),
				allocator,
			)
			if err != .None {
				delete(track.rotate, allocator)
				delete(track.translate, allocator)
				delete(track_order, context.temp_allocator)
				_rig_compiled_animation_destroy(&animation, allocator)
				return {}, err
			}
			animation.tracks[track_index] = track
		}
		delete(track_order, context.temp_allocator)

		events, events_err := make([]Rig_Event, len(source.events), allocator)
		if events_err != nil {
			_rig_fail(&ctx, .Allocation_Failed, field, "allocation failed")
			_rig_compiled_animation_destroy(&animation, allocator)
			return {}, ctx.err
		}
		animation.events = events
		for event, event_index in source.events {
			animation.events[event_index].time = event.time
			event_name_ok: bool
			animation.events[event_index].name, event_name_ok = _rig_clone(
				&ctx,
				event.name,
				_rig_field(field, "events"),
			)
			if !event_name_ok {
				err = ctx.err
				_rig_compiled_animation_destroy(&animation, allocator)
				return {}, err
			}
		}
		slice.stable_sort_by(animation.events, proc(left, right: Rig_Event) -> bool {
			if left.time != right.time {
				return left.time < right.time
			}
			return left.name < right.name
		})
		result.animations[animation_index] = animation
	}

	err = .None
	return result, err
}

@(private)
_rig_compile_rotate_keys :: proc(
	ctx: ^_Rig_Context,
	source: []Rig_Key,
	field: string,
	allocator: runtime.Allocator,
) -> (
	keys: []Rig_Key,
	err: Rig_Error,
) {
	if len(source) == 0 {
		return nil, .None
	}
	result, result_err := make([]Rig_Key, len(source), allocator)
	if result_err != nil {
		_rig_fail(ctx, .Allocation_Failed, field, "allocation failed")
		return nil, ctx.err
	}
	copy(result, source)
	slice.stable_sort_by(result, proc(left, right: Rig_Key) -> bool {
		return left.time < right.time
	})
	return result, .None
}

@(private)
_rig_compile_vec_keys :: proc(
	ctx: ^_Rig_Context,
	source: []Rig_Vec_Key,
	field: string,
	allocator: runtime.Allocator,
) -> (
	keys: []Rig_Compiled_Vec_Key,
	err: Rig_Error,
) {
	if len(source) == 0 {
		return nil, .None
	}
	result, result_err := make([]Rig_Compiled_Vec_Key, len(source), allocator)
	if result_err != nil {
		_rig_fail(ctx, .Allocation_Failed, field, "allocation failed")
		return nil, ctx.err
	}
	for key, index in source {
		result[index] = Rig_Compiled_Vec_Key {
			time  = key.time,
			value = [2]f64{key.value.x, key.value.y},
		}
	}
	slice.stable_sort_by(result, proc(left, right: Rig_Compiled_Vec_Key) -> bool {
		return left.time < right.time
	})
	return result, .None
}

// rig_compiled_to_json returns the canonical compiled rig JSON.
//
// The output is pretty-printed with two spaces and ends in one newline. The
// caller owns the bytes and frees them with the same allocator.
rig_compiled_to_json :: proc(
	compiled: ^Rig_Compiled,
	allocator := context.allocator,
) -> (
	data: []byte,
	err: Rig_Error,
) {
	if compiled == nil {
		return nil, .Invalid_Field
	}
	options := json.Marshal_Options {
		spec             = .JSON,
		pretty           = true,
		use_spaces       = true,
		spaces           = 2,
		sort_maps_by_key = true,
	}
	encoded, marshal_err := json.marshal(compiled^, options, allocator)
	if marshal_err != nil {
		return nil, .Invalid_JSON
	}
	with_newline, newline_err := make([]u8, len(encoded) + 1, allocator)
	if newline_err != nil {
		delete(encoded, allocator)
		return nil, .Allocation_Failed
	}
	copy(with_newline, encoded)
	with_newline[len(encoded)] = '\n'
	delete(encoded, allocator)
	return with_newline, .None
}

// rig_source_destroy frees every bone, slot, track, key, event, and string.
rig_source_destroy :: proc(rig: ^Rig_Source, allocator := context.allocator) {
	if rig == nil {
		return
	}
	_rig_free_bones(rig.bones, allocator)
	delete(rig.bones, allocator)
	_rig_free_slots(rig.slots, allocator)
	delete(rig.slots, allocator)
	_rig_free_animations(rig.animations, allocator)
	delete(rig.animations, allocator)
	delete(rig.name, allocator)
	delete(rig.art, allocator)
	delete(rig.output, allocator)
	rig^ = {}
}

// rig_compiled_destroy frees every compiled bone, slot, track, key, event, and
// string. It is safe to call twice.
rig_compiled_destroy :: proc(compiled: ^Rig_Compiled, allocator := context.allocator) {
	if compiled == nil {
		return
	}
	for &bone in compiled.bones {
		delete(bone.name, allocator)
	}
	delete(compiled.bones, allocator)
	for &slot in compiled.slots {
		delete(slot.part, allocator)
	}
	delete(compiled.slots, allocator)
	for &animation in compiled.animations {
		_rig_compiled_animation_destroy(&animation, allocator)
	}
	delete(compiled.animations, allocator)
	delete(compiled.name, allocator)
	delete(compiled.atlas, allocator)
	compiled^ = {}
}

@(private)
_rig_compiled_animation_destroy :: proc(
	animation: ^Rig_Compiled_Animation,
	allocator: runtime.Allocator,
) {
	if animation == nil {
		return
	}
	for &track in animation.tracks {
		delete(track.rotate, allocator)
		delete(track.translate, allocator)
		delete(track.scale, allocator)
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
_rig_source_track_destroy :: proc(track: ^Rig_Source_Track, allocator: runtime.Allocator) {
	if track == nil {
		return
	}
	delete(track.bone_name, allocator)
	delete(track.rotate, allocator)
	delete(track.translate, allocator)
	delete(track.scale, allocator)
	track^ = {}
}

@(private)
_rig_source_animation_destroy :: proc(
	animation: ^Rig_Source_Animation,
	allocator: runtime.Allocator,
) {
	if animation == nil {
		return
	}
	for &track in animation.tracks {
		_rig_source_track_destroy(&track, allocator)
	}
	delete(animation.tracks, allocator)
	_rig_free_events(animation.events, allocator)
	delete(animation.events, allocator)
	delete(animation.name, allocator)
	animation^ = {}
}

@(private)
_rig_free_bones :: proc(bones: []Rig_Source_Bone, allocator: runtime.Allocator) {
	for &bone in bones {
		delete(bone.name, allocator)
		delete(bone.parent_name, allocator)
	}
}

@(private)
_rig_free_slots :: proc(slots: []Rig_Source_Slot, allocator: runtime.Allocator) {
	for &slot in slots {
		delete(slot.part, allocator)
		delete(slot.bone_name, allocator)
	}
}

@(private)
_rig_free_events :: proc(events: []Rig_Event, allocator: runtime.Allocator) {
	for &event in events {
		delete(event.name, allocator)
	}
}

@(private)
_rig_free_animations :: proc(animations: []Rig_Source_Animation, allocator: runtime.Allocator) {
	for &animation in animations {
		_rig_source_animation_destroy(&animation, allocator)
	}
}

// rig_sample_rotation samples a rotate channel.
//
// It holds the first value before the first key and the last value after the
// last key. Between keys it uses the shortest path and returns the start value
// plus the scaled shortest delta. Degrees stay in degrees.
rig_sample_rotation :: proc(keys: []Rig_Key, time: f64) -> f64 {
	if len(keys) == 0 {
		return 0
	}
	if time <= keys[0].time {
		return keys[0].value
	}
	last := keys[len(keys) - 1]
	if time >= last.time {
		return last.value
	}
	for index in 1 ..< len(keys) {
		right := keys[index]
		if time > right.time {
			continue
		}
		left := keys[index - 1]
		span := right.time - left.time
		if span <= 0 {
			return right.value
		}
		factor := (time - left.time) / span
		delta := _rig_shortest_delta(right.value - left.value)
		return left.value + delta * factor
	}
	return last.value
}

// rig_sample_translate samples a translate channel.
//
// It holds the first value before the first key and the last value after the
// last key. Between keys it interpolates linearly. An empty channel returns
// zero.
rig_sample_translate :: proc(keys: []Rig_Compiled_Vec_Key, time: f64) -> Vec2 {
	if len(keys) == 0 {
		return {}
	}
	if time <= keys[0].time {
		return Vec2{keys[0].value[0], keys[0].value[1]}
	}
	last := keys[len(keys) - 1]
	if time >= last.time {
		return Vec2{last.value[0], last.value[1]}
	}
	for index in 1 ..< len(keys) {
		right := keys[index]
		if time > right.time {
			continue
		}
		left := keys[index - 1]
		span := right.time - left.time
		if span <= 0 {
			return Vec2{right.value[0], right.value[1]}
		}
		factor := (time - left.time) / span
		return Vec2 {
			left.value[0] + (right.value[0] - left.value[0]) * factor,
			left.value[1] + (right.value[1] - left.value[1]) * factor,
		}
	}
	return Vec2{last.value[0], last.value[1]}
}

// rig_sample_scale samples a scale channel.
//
// It holds the first value before the first key and the last value after the
// last key. Between keys it interpolates linearly. An empty channel returns
// one.
rig_sample_scale :: proc(keys: []Rig_Compiled_Vec_Key, time: f64) -> Vec2 {
	if len(keys) == 0 {
		return Vec2{1, 1}
	}
	return rig_sample_translate(keys, time)
}

@(private)
_rig_shortest_delta :: proc(delta: f64) -> f64 {
	wrapped := delta - 360 * math.floor((delta + 180) / 360)
	if wrapped <= -180 {
		wrapped += 360
	}
	return wrapped
}

// rig_compiled_parse parses and validates compiled rig JSON.
//
// The caller owns the result and the report, and frees them with
// rig_compiled_destroy and report_destroy. file names the document in
// diagnostics.
rig_compiled_parse :: proc(
	data: []byte,
	file: string,
	allocator := context.allocator,
) -> (
	compiled: Rig_Compiled,
	report: Report,
	err: Rig_Error,
) {
	report = report_init(allocator)
	compiled, err = _rig_compiled_parse_into(data, file, &report, allocator)
	return compiled, report, err
}

@(private)
_rig_compiled_parse_into :: proc(
	data: []byte,
	file: string,
	report: ^Report,
	allocator: runtime.Allocator,
) -> (
	compiled: Rig_Compiled,
	err: Rig_Error,
) {
	ctx := _Rig_Context {
		file      = file,
		report    = report,
		allocator = allocator,
	}
	parsed: Rig_Compiled
	defer if err != .None {
		rig_compiled_destroy(&parsed, allocator)
	}

	if _asset_pack_is_null_root(data) {
		_rig_fail(&ctx, .Invalid_JSON, "", "compiled rig document is null")
		err = ctx.err
		return {}, err
	}
	fields: map[string]json.Value
	unmarshal_err := json.unmarshal(data, &fields, allocator = allocator)
	defer json.destroy_value(json.Object(fields), allocator)
	if unmarshal_err != nil {
		_rig_fail(&ctx, .Invalid_JSON, "", "compiled rig document is not valid JSON")
		err = ctx.err
		return {}, err
	}
	if duplicate, duplicate_found := _rig_json_duplicate_key(data, allocator); duplicate_found {
		_rig_fail(
			&ctx,
			.Duplicate_Name,
			duplicate,
			fmt.tprintf("key %q appears more than once", duplicate),
		)
		delete(duplicate, allocator)
		err = ctx.err
		return {}, err
	}
	if !_rig_check_fields(
		&ctx,
		json.Object(fields),
		"",
		[]string{"version", "name", "atlas", "bones", "slots", "animations"},
	) {
		err = ctx.err
		return {}, err
	}

	version_value, version_found := fields["version"]
	if !version_found {
		_rig_fail(&ctx, .Missing_Field, "version", "compiled rig needs a version")
		err = ctx.err
		return {}, err
	}
	version, version_ok := _asset_pack_json_int(version_value)
	if !version_ok || version != RIG_SCHEMA_VERSION {
		_rig_fail(&ctx, .Unsupported_Version, "version", "unsupported compiled rig version")
		err = ctx.err
		return {}, err
	}
	parsed.version = version

	name_value, name_found := fields["name"]
	if !name_found {
		_rig_fail(&ctx, .Missing_Field, "name", "compiled rig needs a name")
		err = ctx.err
		return {}, err
	}
	name, name_ok := _asset_pack_json_string(name_value)
	if !name_ok || name == "" {
		_rig_fail(&ctx, .Invalid_Field, "name", "compiled rig name must be a non-empty string")
		err = ctx.err
		return {}, err
	}
	name_clone_ok: bool
	parsed.name, name_clone_ok = _rig_clone(&ctx, name, "name")
	if !name_clone_ok {
		err = ctx.err
		return {}, err
	}

	atlas_value, atlas_found := fields["atlas"]
	if !atlas_found {
		_rig_fail(&ctx, .Missing_Field, "atlas", "compiled rig needs an atlas path")
		err = ctx.err
		return {}, err
	}
	atlas, atlas_ok := _asset_pack_json_string(atlas_value)
	if !atlas_ok || atlas == "" || !vector_path_is_pack_relative(atlas) {
		_rig_fail(&ctx, .Invalid_Field, "atlas", "atlas must be a pack-relative path")
		err = ctx.err
		return {}, err
	}
	atlas_clone_ok: bool
	parsed.atlas, atlas_clone_ok = _rig_clone(&ctx, atlas, "atlas")
	if !atlas_clone_ok {
		err = ctx.err
		return {}, err
	}

	bones_value, bones_found := fields["bones"]
	if !bones_found {
		_rig_fail(&ctx, .Missing_Field, "bones", "compiled rig needs a bones array")
		err = ctx.err
		return {}, err
	}
	bones_ok: bool
	parsed.bones, bones_ok = _rig_compiled_parse_bones(&ctx, bones_value)
	if !bones_ok {
		err = ctx.err
		return {}, err
	}

	slots_value, slots_found := fields["slots"]
	if !slots_found {
		_rig_fail(&ctx, .Missing_Field, "slots", "compiled rig needs a slots array")
		err = ctx.err
		return {}, err
	}
	slots_ok: bool
	parsed.slots, slots_ok = _rig_compiled_parse_slots(&ctx, slots_value, len(parsed.bones))
	if !slots_ok {
		err = ctx.err
		return {}, err
	}

	animations_value, animations_found := fields["animations"]
	if !animations_found {
		_rig_fail(&ctx, .Missing_Field, "animations", "compiled rig needs an animations array")
		err = ctx.err
		return {}, err
	}
	animations_ok: bool
	parsed.animations, animations_ok = _rig_compiled_parse_animations(
		&ctx,
		animations_value,
		len(parsed.bones),
	)
	if !animations_ok {
		err = ctx.err
		return {}, err
	}

	err = .None
	return parsed, err
}

@(private)
_rig_compiled_parse_bones :: proc(
	ctx: ^_Rig_Context,
	value: json.Value,
) -> (
	bones: []Rig_Compiled_Bone,
	ok: bool,
) {
	array, array_ok := value.(json.Array)
	if !array_ok {
		return nil, _rig_fail(ctx, .Invalid_Field, "bones", "bones must be an array")
	}
	result, result_err := make([]Rig_Compiled_Bone, len(array), ctx.allocator)
	if result_err != nil {
		return nil, _rig_fail(ctx, .Allocation_Failed, "bones", "allocation failed")
	}
	names, names_err := make(map[string]bool, len(array), ctx.allocator)
	if names_err != nil {
		delete(result, ctx.allocator)
		return nil, _rig_fail(ctx, .Allocation_Failed, "bones", "allocation failed")
	}
	defer delete(names)
	for element, index in array {
		field := _rig_index_field("bones", index)
		record, record_ok := element.(json.Object)
		if !record_ok {
			_rig_free_compiled_bones(result[:index], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, _rig_fail(ctx, .Invalid_Field, field, "bone must be an object")
		}
		if !_rig_check_fields(
			ctx,
			record,
			field,
			[]string{"name", "parent", "offset", "rotation", "scale", "length"},
		) {
			_rig_free_compiled_bones(result[:index], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, false
		}
		name_value, name_found := record["name"]
		if !name_found {
			_rig_free_compiled_bones(result[:index], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, _rig_fail(
				ctx,
				.Missing_Field,
				_rig_field(field, "name"),
				"bone needs a name",
			)
		}
		name, name_ok := _asset_pack_json_string(name_value)
		if !name_ok || name == "" {
			_rig_free_compiled_bones(result[:index], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, _rig_fail(
				ctx,
				.Invalid_Field,
				_rig_field(field, "name"),
				"bone name must be a non-empty string",
			)
		}
		if names[name] {
			_rig_free_compiled_bones(result[:index], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, _rig_fail(ctx, .Duplicate_Name, field, "bone name appears more than once")
		}
		names[name] = true
		name_clone_ok: bool
		result[index].name, name_clone_ok = _rig_clone(ctx, name, _rig_field(field, "name"))
		if !name_clone_ok {
			_rig_free_compiled_bones(result[:index], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, false
		}

		parent_value, parent_found := record["parent"]
		if !parent_found {
			_rig_free_compiled_bones(result[:index + 1], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, _rig_fail(
				ctx,
				.Missing_Field,
				_rig_field(field, "parent"),
				"bone needs a parent index",
			)
		}
		parent, parent_ok := _asset_pack_json_int(parent_value)
		if !parent_ok || parent < -1 || parent >= len(array) {
			_rig_free_compiled_bones(result[:index + 1], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, _rig_fail(
				ctx,
				.Invalid_Field,
				_rig_field(field, "parent"),
				"bone parent must be -1 or a bone index",
			)
		}
		result[index].parent = parent

		offset, offset_ok := _rig_compiled_required_vec2(ctx, record, field, "offset")
		if !offset_ok {
			_rig_free_compiled_bones(result[:index + 1], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, false
		}
		result[index].offset = offset
		rotation, rotation_ok := _rig_compiled_required_float(ctx, record, field, "rotation")
		if !rotation_ok {
			_rig_free_compiled_bones(result[:index + 1], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, false
		}
		result[index].rotation = rotation
		scale, scale_ok := _rig_compiled_required_vec2(ctx, record, field, "scale")
		if !scale_ok {
			_rig_free_compiled_bones(result[:index + 1], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, false
		}
		result[index].scale = scale
		length, length_ok := _rig_compiled_required_float(ctx, record, field, "length")
		if !length_ok {
			_rig_free_compiled_bones(result[:index + 1], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, false
		}
		result[index].length = length
	}
	if !_rig_compiled_check_parent_cycles(ctx, result) {
		_rig_free_compiled_bones(result, ctx.allocator)
		delete(result, ctx.allocator)
		return nil, false
	}
	return result, true
}

@(private)
_rig_compiled_parse_slots :: proc(
	ctx: ^_Rig_Context,
	value: json.Value,
	bone_count: int,
) -> (
	slots: []Rig_Compiled_Slot,
	ok: bool,
) {
	array, array_ok := value.(json.Array)
	if !array_ok {
		return nil, _rig_fail(ctx, .Invalid_Field, "slots", "slots must be an array")
	}
	result, result_err := make([]Rig_Compiled_Slot, len(array), ctx.allocator)
	if result_err != nil {
		return nil, _rig_fail(ctx, .Allocation_Failed, "slots", "allocation failed")
	}
	for element, index in array {
		field := _rig_index_field("slots", index)
		record, record_ok := element.(json.Object)
		if !record_ok {
			_rig_free_compiled_slots(result[:index], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, _rig_fail(ctx, .Invalid_Field, field, "slot must be an object")
		}
		if !_rig_check_fields(
			ctx,
			record,
			field,
			[]string{"part", "bone", "offset", "rotation", "scale", "z", "tile"},
		) {
			_rig_free_compiled_slots(result[:index], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, false
		}
		part_value, part_found := record["part"]
		if !part_found {
			_rig_free_compiled_slots(result[:index], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, _rig_fail(
				ctx,
				.Missing_Field,
				_rig_field(field, "part"),
				"slot needs a part",
			)
		}
		part, part_ok := _asset_pack_json_string(part_value)
		if !part_ok || part == "" {
			_rig_free_compiled_slots(result[:index], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, _rig_fail(
				ctx,
				.Invalid_Field,
				_rig_field(field, "part"),
				"slot part must be a non-empty string",
			)
		}
		part_clone_ok: bool
		result[index].part, part_clone_ok = _rig_clone(ctx, part, _rig_field(field, "part"))
		if !part_clone_ok {
			_rig_free_compiled_slots(result[:index], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, false
		}

		bone_value, bone_found := record["bone"]
		if !bone_found {
			_rig_free_compiled_slots(result[:index + 1], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, _rig_fail(
				ctx,
				.Missing_Field,
				_rig_field(field, "bone"),
				"slot needs a bone",
			)
		}
		bone, bone_ok := _asset_pack_json_int(bone_value)
		if !bone_ok || bone < 0 || bone >= bone_count {
			_rig_free_compiled_slots(result[:index + 1], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, _rig_fail(
				ctx,
				.Invalid_Field,
				_rig_field(field, "bone"),
				"slot bone must be a bone index",
			)
		}
		result[index].bone = bone

		offset, offset_ok := _rig_compiled_required_vec2(ctx, record, field, "offset")
		if !offset_ok {
			_rig_free_compiled_slots(result[:index + 1], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, false
		}
		result[index].offset = offset
		rotation, rotation_ok := _rig_compiled_required_float(ctx, record, field, "rotation")
		if !rotation_ok {
			_rig_free_compiled_slots(result[:index + 1], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, false
		}
		result[index].rotation = rotation
		scale, scale_ok := _rig_compiled_required_vec2(ctx, record, field, "scale")
		if !scale_ok {
			_rig_free_compiled_slots(result[:index + 1], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, false
		}
		result[index].scale = scale
		z, z_ok := _rig_compiled_required_int(ctx, record, field, "z")
		if !z_ok {
			_rig_free_compiled_slots(result[:index + 1], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, false
		}
		result[index].z = z

		tile_value, tile_found := record["tile"]
		if !tile_found {
			_rig_free_compiled_slots(result[:index + 1], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, _rig_fail(
				ctx,
				.Missing_Field,
				_rig_field(field, "tile"),
				"slot needs a tile",
			)
		}
		tile, tile_ok := _rig_compiled_parse_tile(ctx, tile_value, _rig_field(field, "tile"))
		if !tile_ok {
			_rig_free_compiled_slots(result[:index + 1], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, false
		}
		result[index].tile = tile
	}
	return result, true
}

@(private)
_rig_compiled_parse_tile :: proc(
	ctx: ^_Rig_Context,
	value: json.Value,
	field: string,
) -> (
	tile: Rig_Tile,
	ok: bool,
) {
	record, record_ok := value.(json.Object)
	if !record_ok {
		return {}, _rig_fail(ctx, .Invalid_Field, field, "tile must be an object")
	}
	if !_rig_check_fields(ctx, record, field, []string{"source", "origin"}) {
		return {}, false
	}
	source_value, source_found := record["source"]
	if !source_found {
		return {}, _rig_fail(ctx, .Missing_Field, _rig_field(field, "source"), "tile needs a source rect")
	}
	source_array, source_ok := source_value.(json.Array)
	if !source_ok || len(source_array) != 4 {
		return {}, _rig_fail(ctx, .Invalid_Field, _rig_field(field, "source"), "tile source must hold four integers")
	}
	for element, index in source_array {
		number, number_ok := _asset_pack_json_int(element)
		if !number_ok {
			return {}, _rig_fail(ctx, .Invalid_Field, _rig_field(field, "source"), "tile source must hold four integers")
		}
		tile.source[index] = number
	}
	if tile.source[0] < 0 || tile.source[1] < 0 || tile.source[2] <= 0 || tile.source[3] <= 0 {
		return {}, _rig_fail(ctx, .Invalid_Field, _rig_field(field, "source"), "tile source must have non-negative x and y and a positive size")
	}

	origin_value, origin_found := record["origin"]
	if !origin_found {
		return {}, _rig_fail(ctx, .Missing_Field, _rig_field(field, "origin"), "tile needs an origin")
	}
	origin, origin_ok := _rig_parse_f64_array2(ctx, origin_value, _rig_field(field, "origin"))
	if !origin_ok {
		return {}, false
	}
	tile.origin = origin
	return tile, true
}

@(private)
_rig_compiled_parse_animations :: proc(
	ctx: ^_Rig_Context,
	value: json.Value,
	bone_count: int,
) -> (
	animations: []Rig_Compiled_Animation,
	ok: bool,
) {
	array, array_ok := value.(json.Array)
	if !array_ok {
		return nil, _rig_fail(ctx, .Invalid_Field, "animations", "animations must be an array")
	}
	result, result_err := make([]Rig_Compiled_Animation, len(array), ctx.allocator)
	if result_err != nil {
		return nil, _rig_fail(ctx, .Allocation_Failed, "animations", "allocation failed")
	}
	names, names_err := make(map[string]bool, len(array), ctx.allocator)
	if names_err != nil {
		delete(result, ctx.allocator)
		return nil, _rig_fail(ctx, .Allocation_Failed, "animations", "allocation failed")
	}
	defer delete(names)
	for element, index in array {
		field := _rig_index_field("animations", index)
		record, record_ok := element.(json.Object)
		if !record_ok {
			_rig_free_compiled_animations(result[:index], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, _rig_fail(ctx, .Invalid_Field, field, "animation must be an object")
		}
		if !_rig_check_fields(
			ctx,
			record,
			field,
			[]string{"name", "duration", "loop", "tracks", "events"},
		) {
			_rig_free_compiled_animations(result[:index], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, false
		}
		name_value, name_found := record["name"]
		if !name_found {
			_rig_free_compiled_animations(result[:index], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, _rig_fail(
				ctx,
				.Missing_Field,
				_rig_field(field, "name"),
				"animation needs a name",
			)
		}
		name, name_ok := _asset_pack_json_string(name_value)
		if !name_ok || name == "" {
			_rig_free_compiled_animations(result[:index], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, _rig_fail(
				ctx,
				.Invalid_Field,
				_rig_field(field, "name"),
				"animation name must be a non-empty string",
			)
		}
		if names[name] {
			_rig_free_compiled_animations(result[:index], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, _rig_fail(
				ctx,
				.Duplicate_Name,
				field,
				"animation name appears more than once",
			)
		}
		names[name] = true
		name_clone_ok: bool
		result[index].name, name_clone_ok = _rig_clone(ctx, name, _rig_field(field, "name"))
		if !name_clone_ok {
			_rig_free_compiled_animations(result[:index], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, false
		}

		duration_value, duration_found := record["duration"]
		if !duration_found {
			_rig_free_compiled_animations(result[:index + 1], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, _rig_fail(
				ctx,
				.Missing_Field,
				_rig_field(field, "duration"),
				"animation needs a duration",
			)
		}
		duration, duration_ok := _rig_json_float(duration_value)
		if !duration_ok || duration <= 0 {
			_rig_free_compiled_animations(result[:index + 1], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, _rig_fail(
				ctx,
				.Invalid_Field,
				_rig_field(field, "duration"),
				"duration must be a finite number greater than zero",
			)
		}
		result[index].duration = duration

		loop_value, loop_found := record["loop"]
		if !loop_found {
			_rig_free_compiled_animations(result[:index + 1], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, _rig_fail(
				ctx,
				.Missing_Field,
				_rig_field(field, "loop"),
				"animation needs a loop flag",
			)
		}
		loop, loop_ok := _rig_json_bool(loop_value)
		if !loop_ok {
			_rig_free_compiled_animations(result[:index + 1], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, _rig_fail(
				ctx,
				.Invalid_Field,
				_rig_field(field, "loop"),
				"loop must be a boolean",
			)
		}
		result[index].loop = loop

		tracks_value, tracks_found := record["tracks"]
		if !tracks_found {
			_rig_free_compiled_animations(result[:index + 1], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, _rig_fail(
				ctx,
				.Missing_Field,
				_rig_field(field, "tracks"),
				"animation needs tracks",
			)
		}
		tracks, tracks_ok := _rig_compiled_parse_tracks(
			ctx,
			tracks_value,
			_rig_field(field, "tracks"),
			duration,
			bone_count,
		)
		if !tracks_ok {
			_rig_free_compiled_animations(result[:index + 1], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, false
		}
		result[index].tracks = tracks

		events_value, events_found := record["events"]
		if !events_found {
			_rig_free_compiled_animations(result[:index + 1], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, _rig_fail(
				ctx,
				.Missing_Field,
				_rig_field(field, "events"),
				"animation needs events",
			)
		}
		events, events_ok := _rig_compiled_parse_events(
			ctx,
			events_value,
			_rig_field(field, "events"),
			duration,
		)
		if !events_ok {
			_rig_free_compiled_animations(result[:index + 1], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, false
		}
		result[index].events = events
	}
	return result, true
}

@(private)
_rig_compiled_parse_tracks :: proc(
	ctx: ^_Rig_Context,
	value: json.Value,
	field: string,
	duration: f64,
	bone_count: int,
) -> (
	tracks: []Rig_Compiled_Track,
	ok: bool,
) {
	array, array_ok := value.(json.Array)
	if !array_ok {
		return nil, _rig_fail(ctx, .Invalid_Field, field, "tracks must be an array")
	}
	result, result_err := make([]Rig_Compiled_Track, len(array), ctx.allocator)
	if result_err != nil {
		return nil, _rig_fail(ctx, .Allocation_Failed, field, "allocation failed")
	}
	seen, seen_err := make(map[int]bool, len(array), ctx.allocator)
	if seen_err != nil {
		delete(result, ctx.allocator)
		return nil, _rig_fail(ctx, .Allocation_Failed, field, "allocation failed")
	}
	defer delete(seen)
	for element, index in array {
		track_field := _rig_index_field(field, index)
		record, record_ok := element.(json.Object)
		if !record_ok {
			_rig_free_compiled_tracks(result[:index], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, _rig_fail(ctx, .Invalid_Field, track_field, "track must be an object")
		}
		if !_rig_check_fields(
			ctx,
			record,
			track_field,
			[]string{"bone", "rotate", "translate", "scale"},
		) {
			_rig_free_compiled_tracks(result[:index], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, false
		}
		bone_value, bone_found := record["bone"]
		if !bone_found {
			_rig_free_compiled_tracks(result[:index], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, _rig_fail(
				ctx,
				.Missing_Field,
				_rig_field(track_field, "bone"),
				"track needs a bone index",
			)
		}
		bone, bone_ok := _asset_pack_json_int(bone_value)
		if !bone_ok || bone < 0 || bone >= bone_count {
			_rig_free_compiled_tracks(result[:index], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, _rig_fail(
				ctx,
				.Invalid_Field,
				_rig_field(track_field, "bone"),
				"track bone must be a bone index",
			)
		}
		if seen[bone] {
			_rig_free_compiled_tracks(result[:index], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, _rig_fail(
				ctx,
				.Duplicate_Name,
				track_field,
				"track bone appears more than once",
			)
		}
		seen[bone] = true
		result[index].bone = bone

		if rotate_value, rotate_found := record["rotate"]; rotate_found {
			rotate, rotate_ok := _rig_compiled_parse_rotate_keys(
				ctx,
				rotate_value,
				_rig_field(track_field, "rotate"),
				duration,
				ctx.allocator,
			)
			if !rotate_ok {
				_rig_free_compiled_tracks(result[:index + 1], ctx.allocator)
				delete(result, ctx.allocator)
				return nil, false
			}
			result[index].rotate = rotate
		}
		if translate_value, translate_found := record["translate"]; translate_found {
			translate, translate_ok := _rig_compiled_parse_vec_keys(
				ctx,
				translate_value,
				_rig_field(track_field, "translate"),
				duration,
				ctx.allocator,
			)
			if !translate_ok {
				_rig_free_compiled_tracks(result[:index + 1], ctx.allocator)
				delete(result, ctx.allocator)
				return nil, false
			}
			result[index].translate = translate
		}
		if scale_value, scale_found := record["scale"]; scale_found {
			scale, scale_ok := _rig_compiled_parse_vec_keys(
				ctx,
				scale_value,
				_rig_field(track_field, "scale"),
				duration,
				ctx.allocator,
			)
			if !scale_ok {
				_rig_free_compiled_tracks(result[:index + 1], ctx.allocator)
				delete(result, ctx.allocator)
				return nil, false
			}
			result[index].scale = scale
		}
		if len(result[index].rotate) == 0 &&
		   len(result[index].translate) == 0 &&
		   len(result[index].scale) == 0 {
			_rig_free_compiled_tracks(result[:index + 1], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, _rig_fail(
				ctx,
				.Invalid_Field,
				track_field,
				"track must have at least one key in one channel",
			)
		}
	}
	return result, true
}

@(private)
_rig_compiled_parse_rotate_keys :: proc(
	ctx: ^_Rig_Context,
	value: json.Value,
	field: string,
	duration: f64,
	allocator: runtime.Allocator,
) -> (
	keys: []Rig_Key,
	ok: bool,
) {
	array, array_ok := value.(json.Array)
	if !array_ok {
		return nil, _rig_fail(ctx, .Invalid_Field, field, "channel must be an array")
	}
	result, result_err := make([]Rig_Key, len(array), allocator)
	if result_err != nil {
		return nil, _rig_fail(ctx, .Allocation_Failed, field, "allocation failed")
	}
	previous := f64(0)
	for element, index in array {
		key_field := _rig_index_field(field, index)
		record, record_ok := element.(json.Object)
		if !record_ok {
			delete(result, allocator)
			return nil, _rig_fail(ctx, .Invalid_Field, key_field, "key must be an object")
		}
		if !_rig_check_fields(ctx, record, key_field, []string{"time", "value"}) {
			delete(result, allocator)
			return nil, false
		}
		time_value, time_found := record["time"]
		if !time_found {
			delete(result, allocator)
			return nil, _rig_fail(
				ctx,
				.Missing_Field,
				_rig_field(key_field, "time"),
				"key needs a time",
			)
		}
		time_number, time_ok := _rig_json_float(time_value)
		if !time_ok {
			delete(result, allocator)
			return nil, _rig_fail(
				ctx,
				.Invalid_Field,
				_rig_field(key_field, "time"),
				"key time must be a finite number",
			)
		}
		if time_number < 0 || time_number > duration {
			delete(result, allocator)
			return nil, _rig_fail(
				ctx,
				.Invalid_Time,
				_rig_field(key_field, "time"),
				"key time must be inside the animation duration",
			)
		}
		if index > 0 {
			if time_number == previous {
				delete(result, allocator)
				return nil, _rig_fail(
					ctx,
					.Duplicate_Key,
					field,
					"track has two keys at the same time",
				)
			}
			if time_number < previous {
				delete(result, allocator)
				return nil, _rig_fail(ctx, .Invalid_Field, field, "key times must be sorted")
			}
		}
		previous = time_number
		value_value, value_found := record["value"]
		if !value_found {
			delete(result, allocator)
			return nil, _rig_fail(
				ctx,
				.Missing_Field,
				_rig_field(key_field, "value"),
				"key needs a value",
			)
		}
		number, number_ok := _rig_json_float(value_value)
		if !number_ok {
			delete(result, allocator)
			return nil, _rig_fail(
				ctx,
				.Invalid_Field,
				_rig_field(key_field, "value"),
				"key value must be a finite number",
			)
		}
		result[index] = Rig_Key {
			time  = time_number,
			value = number,
		}
	}
	return result, true
}

@(private)
_rig_compiled_parse_vec_keys :: proc(
	ctx: ^_Rig_Context,
	value: json.Value,
	field: string,
	duration: f64,
	allocator: runtime.Allocator,
) -> (
	keys: []Rig_Compiled_Vec_Key,
	ok: bool,
) {
	array, array_ok := value.(json.Array)
	if !array_ok {
		return nil, _rig_fail(ctx, .Invalid_Field, field, "channel must be an array")
	}
	result, result_err := make([]Rig_Compiled_Vec_Key, len(array), allocator)
	if result_err != nil {
		return nil, _rig_fail(ctx, .Allocation_Failed, field, "allocation failed")
	}
	previous := f64(0)
	for element, index in array {
		key_field := _rig_index_field(field, index)
		record, record_ok := element.(json.Object)
		if !record_ok {
			delete(result, allocator)
			return nil, _rig_fail(ctx, .Invalid_Field, key_field, "key must be an object")
		}
		if !_rig_check_fields(ctx, record, key_field, []string{"time", "value"}) {
			delete(result, allocator)
			return nil, false
		}
		time_value, time_found := record["time"]
		if !time_found {
			delete(result, allocator)
			return nil, _rig_fail(
				ctx,
				.Missing_Field,
				_rig_field(key_field, "time"),
				"key needs a time",
			)
		}
		time_number, time_ok := _rig_json_float(time_value)
		if !time_ok {
			delete(result, allocator)
			return nil, _rig_fail(
				ctx,
				.Invalid_Field,
				_rig_field(key_field, "time"),
				"key time must be a finite number",
			)
		}
		if time_number < 0 || time_number > duration {
			delete(result, allocator)
			return nil, _rig_fail(
				ctx,
				.Invalid_Time,
				_rig_field(key_field, "time"),
				"key time must be inside the animation duration",
			)
		}
		if index > 0 {
			if time_number == previous {
				delete(result, allocator)
				return nil, _rig_fail(
					ctx,
					.Duplicate_Key,
					field,
					"track has two keys at the same time",
				)
			}
			if time_number < previous {
				delete(result, allocator)
				return nil, _rig_fail(ctx, .Invalid_Field, field, "key times must be sorted")
			}
		}
		previous = time_number
		value_value, value_found := record["value"]
		if !value_found {
			delete(result, allocator)
			return nil, _rig_fail(
				ctx,
				.Missing_Field,
				_rig_field(key_field, "value"),
				"key needs a value",
			)
		}
		vector, vector_ok := _rig_parse_f64_array2(
			ctx,
			value_value,
			_rig_field(key_field, "value"),
		)
		if !vector_ok {
			delete(result, allocator)
			return nil, false
		}
		result[index] = Rig_Compiled_Vec_Key {
			time  = time_number,
			value = vector,
		}
	}
	return result, true
}

@(private)
_rig_compiled_parse_events :: proc(
	ctx: ^_Rig_Context,
	value: json.Value,
	field: string,
	duration: f64,
) -> (
	events: []Rig_Event,
	ok: bool,
) {
	array, array_ok := value.(json.Array)
	if !array_ok {
		return nil, _rig_fail(ctx, .Invalid_Field, field, "events must be an array")
	}
	result, result_err := make([]Rig_Event, len(array), ctx.allocator)
	if result_err != nil {
		return nil, _rig_fail(ctx, .Allocation_Failed, field, "allocation failed")
	}
	for element, index in array {
		event_field := _rig_index_field(field, index)
		record, record_ok := element.(json.Object)
		if !record_ok {
			_rig_free_events(result[:index], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, _rig_fail(ctx, .Invalid_Field, event_field, "event must be an object")
		}
		if !_rig_check_fields(ctx, record, event_field, []string{"time", "name"}) {
			_rig_free_events(result[:index], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, false
		}
		time_value, time_found := record["time"]
		if !time_found {
			_rig_free_events(result[:index], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, _rig_fail(
				ctx,
				.Missing_Field,
				_rig_field(event_field, "time"),
				"event needs a time",
			)
		}
		time_number, time_ok := _rig_json_float(time_value)
		if !time_ok {
			_rig_free_events(result[:index], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, _rig_fail(
				ctx,
				.Invalid_Field,
				_rig_field(event_field, "time"),
				"event time must be a finite number",
			)
		}
		if time_number < 0 || time_number > duration {
			_rig_free_events(result[:index], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, _rig_fail(
				ctx,
				.Invalid_Event,
				_rig_field(event_field, "time"),
				"event time must be inside the animation duration",
			)
		}
		name_value, name_found := record["name"]
		if !name_found {
			_rig_free_events(result[:index], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, _rig_fail(
				ctx,
				.Missing_Field,
				_rig_field(event_field, "name"),
				"event needs a name",
			)
		}
		name, name_ok := _asset_pack_json_string(name_value)
		if !name_ok || name == "" {
			_rig_free_events(result[:index], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, _rig_fail(
				ctx,
				.Invalid_Field,
				_rig_field(event_field, "name"),
				"event name must be a non-empty string",
			)
		}
		name_clone_ok: bool
		result[index].name, name_clone_ok = _rig_clone(ctx, name, _rig_field(event_field, "name"))
		if !name_clone_ok {
			_rig_free_events(result[:index], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, false
		}
		result[index].time = time_number
	}
	return result, true
}

@(private)
_rig_compiled_required_float :: proc(
	ctx: ^_Rig_Context,
	record: json.Object,
	prefix, member: string,
) -> (
	f64,
	bool,
) {
	value, found := record[member]
	if !found {
		return 0, _rig_fail(ctx, .Missing_Field, _rig_field(prefix, member), "field is missing")
	}
	number, number_ok := _rig_json_float(value)
	if !number_ok {
		return 0, _rig_fail(
			ctx,
			.Invalid_Field,
			_rig_field(prefix, member),
			"field must be a finite number",
		)
	}
	return number, true
}

@(private)
_rig_compiled_required_int :: proc(
	ctx: ^_Rig_Context,
	record: json.Object,
	prefix, member: string,
) -> (
	int,
	bool,
) {
	value, found := record[member]
	if !found {
		return 0, _rig_fail(ctx, .Missing_Field, _rig_field(prefix, member), "field is missing")
	}
	number, number_ok := _asset_pack_json_int(value)
	if !number_ok {
		return 0, _rig_fail(
			ctx,
			.Invalid_Field,
			_rig_field(prefix, member),
			"field must be an integer",
		)
	}
	return number, true
}

@(private)
_rig_compiled_required_vec2 :: proc(
	ctx: ^_Rig_Context,
	record: json.Object,
	prefix, member: string,
) -> (
	[2]f64,
	bool,
) {
	value, found := record[member]
	if !found {
		return {}, _rig_fail(ctx, .Missing_Field, _rig_field(prefix, member), "field is missing")
	}
	return _rig_parse_f64_array2(ctx, value, _rig_field(prefix, member))
}

@(private)
_rig_parse_f64_array2 :: proc(
	ctx: ^_Rig_Context,
	value: json.Value,
	field: string,
) -> (
	[2]f64,
	bool,
) {
	array, array_ok := value.(json.Array)
	if !array_ok || len(array) != 2 {
		return {}, _rig_fail(ctx, .Invalid_Field, field, "value must hold two numbers")
	}
	result: [2]f64
	for element, index in array {
		number, number_ok := _rig_json_float(element)
		if !number_ok {
			return {}, _rig_fail(ctx, .Invalid_Field, field, "value must hold two finite numbers")
		}
		result[index] = number
	}
	return result, true
}

@(private)
_rig_compiled_check_parent_cycles :: proc(ctx: ^_Rig_Context, bones: []Rig_Compiled_Bone) -> bool {
	for index in 0 ..< len(bones) {
		current := index
		steps := 0
		for current != -1 {
			if steps > len(bones) {
				return _rig_fail(
					ctx,
					.Parent_Cycle,
					_rig_field(_rig_index_field("bones", index), "parent"),
					"bone parent chain contains a cycle",
				)
			}
			current = bones[current].parent
			steps += 1
		}
	}
	return true
}

@(private)
_rig_free_compiled_bones :: proc(bones: []Rig_Compiled_Bone, allocator: runtime.Allocator) {
	for &bone in bones {
		delete(bone.name, allocator)
	}
}

@(private)
_rig_free_compiled_slots :: proc(slots: []Rig_Compiled_Slot, allocator: runtime.Allocator) {
	for &slot in slots {
		delete(slot.part, allocator)
	}
}

@(private)
_rig_free_compiled_tracks :: proc(tracks: []Rig_Compiled_Track, allocator: runtime.Allocator) {
	for &track in tracks {
		delete(track.rotate, allocator)
		delete(track.translate, allocator)
		delete(track.scale, allocator)
	}
}

@(private)
_rig_free_compiled_animations :: proc(
	animations: []Rig_Compiled_Animation,
	allocator: runtime.Allocator,
) {
	for &animation in animations {
		_rig_compiled_animation_destroy(&animation, allocator)
	}
}
