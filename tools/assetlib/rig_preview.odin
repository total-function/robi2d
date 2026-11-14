package assetlib

import "base:runtime"
import "core:encoding/json"
import "core:fmt"
import "core:math"
import "core:os"
import "core:strings"

// RIG_PREVIEW_POSE_COUNT is the number of poses drawn in one pose sheet.
RIG_PREVIEW_POSE_COUNT :: 5

// RIG_PREVIEW_STRIP_FRAMES is the number of frames drawn in one animation strip.
RIG_PREVIEW_STRIP_FRAMES :: 12

// RIG_PREVIEW_CELL_SIZE is the side length of one pose cell in pixels.
RIG_PREVIEW_CELL_SIZE :: 128

// RIG_PREVIEW_PADDING is the gap around and between pose cells.
RIG_PREVIEW_PADDING :: 8

// RIG_PREVIEW_MAX_VIEW_SCALE is the largest rig-to-cell scale.
RIG_PREVIEW_MAX_VIEW_SCALE :: 4.0

// _RIG_PREVIEW_POSES_SUFFIX ends one pose sheet file name.
@(private)
_RIG_PREVIEW_POSES_SUFFIX :: "_poses.png"

// _RIG_PREVIEW_STRIP_SUFFIX ends one animation strip file name.
@(private)
_RIG_PREVIEW_STRIP_SUFFIX :: "_strip.png"

@(private)
_Rig_Preview_Bone_World :: struct {
	position: Vec2,
	rotation: f64,
	scale:    Vec2,
}

@(private)
_Rig_Preview_Slot_Transform :: struct {
	position: Vec2,
	rotation: f64,
	scale:    Vec2,
	origin:   Vec2,
	source:   [4]int,
}

@(private)
_Rig_Preview_Bounds :: struct {
	minimum: Vec2,
	maximum: Vec2,
	ok:      bool,
}

// rig_preview_write_poses writes a pose sheet and one strip per animation.
//
// <rig>_poses.png holds RIG_PREVIEW_POSE_COUNT poses of the first animation.
// <rig>_<animation>_strip.png holds RIG_PREVIEW_STRIP_FRAMES frames across the
// full duration of that animation.
//
// The strip name is flat, so two rig and animation pairs can produce the same
// file. Rig `a` with animation `b_c` collides with rig `a_b` with animation `c`.
// Keep a rig name from being another rig name followed by an underscore, or keep
// animation names free of underscores. The current pack has one rig, so it has
// no collision.
//
// Each image is one row of cells on a dark background. Every cell in one image
// shares one centered view scale. Sampling is nearest-neighbor. An unsafe rig or
// animation name is a report error, and no file is written for it. The caller
// owns report and frees it with report_destroy.
rig_preview_write_poses :: proc(
	pack_dir, out_dir: string,
	rig: ^Rig_Compiled,
	report: ^Report,
	allocator := context.allocator,
) -> bool {
	if rig == nil {
		report_add_error(report, "", "name", "compiled rig has no name")
		return false
	}
	if !_rig_preview_name_is_safe(rig.name) {
		report_add_error(
			report,
			"",
			"name",
			fmt.tprintf("rig name %q cannot be used in a pose sheet path", rig.name),
		)
		return false
	}
	for animation in rig.animations {
		if !_rig_preview_name_is_safe(animation.name) {
			report_add_error(
				report,
				"",
				"name",
				fmt.tprintf("animation name %q cannot be used in a strip path", animation.name),
			)
			return false
		}
	}
	if rig.atlas == "" {
		report_add_error(report, "", "atlas", "compiled rig has no atlas image")
		return false
	}
	if !vector_path_is_pack_relative(rig.atlas) {
		report_add_error(
			report,
			rig.atlas,
			"atlas",
			"rig atlas must be relative and stay inside the pack root",
		)
		return false
	}
	atlas_path, atlas_join_err := os.join_path({pack_dir, rig.atlas}, context.temp_allocator)
	if atlas_join_err != nil || !os.is_file(atlas_path) {
		report_add_error(
			report,
			rig.atlas,
			"path",
			"the rig atlas image is missing",
			report_value("present"),
			report_value("missing"),
		)
		return false
	}
	atlas, load_ok := _asset_preview_load_image(atlas_path, rig.atlas, report, allocator)
	if !load_ok {
		return false
	}
	defer png_write_image_destroy(&atlas, allocator)

	sheet, sheet_ok := _rig_preview_render_row(
		rig,
		atlas,
		_rig_preview_first_animation(rig),
		RIG_PREVIEW_POSE_COUNT,
		report,
		allocator,
	)
	if !sheet_ok {
		return false
	}
	defer png_write_image_destroy(&sheet, allocator)

	poses_name := fmt.aprintf(
		"%s%s",
		rig.name,
		_RIG_PREVIEW_POSES_SUFFIX,
		allocator = context.temp_allocator,
	)
	if !_rig_preview_write_image(out_dir, poses_name, sheet, report, allocator) {
		return false
	}

	for &animation in rig.animations {
		strip, strip_ok := _rig_preview_render_row(
			rig,
			atlas,
			&animation,
			RIG_PREVIEW_STRIP_FRAMES,
			report,
			allocator,
		)
		if !strip_ok {
			return false
		}
		strip_name := fmt.aprintf(
			"%s_%s%s",
			rig.name,
			animation.name,
			_RIG_PREVIEW_STRIP_SUFFIX,
			allocator = context.temp_allocator,
		)
		written := _rig_preview_write_image(out_dir, strip_name, strip, report, allocator)
		png_write_image_destroy(&strip, allocator)
		if !written {
			return false
		}
	}
	return true
}

// _rig_preview_first_animation returns the first animation, or nil when the rig
// has none.
@(private)
_rig_preview_first_animation :: proc(rig: ^Rig_Compiled) -> ^Rig_Compiled_Animation {
	if len(rig.animations) == 0 {
		return nil
	}
	return &rig.animations[0]
}

// _rig_preview_write_image writes one preview image under out_dir.
//
// The caller keeps ownership of image and frees it with png_write_image_destroy.
@(private)
_rig_preview_write_image :: proc(
	out_dir, file_name: string,
	image: RGBA_Image,
	report: ^Report,
	allocator: runtime.Allocator,
) -> bool {
	if !_asset_build_ensure_dir(out_dir) {
		report_add_error(report, out_dir, "path", "cannot create the preview directory")
		return false
	}
	output_path, output_join_err := os.join_path({out_dir, file_name}, context.temp_allocator)
	if output_join_err != nil {
		report_add_error(report, out_dir, "path", "cannot build the preview image path")
		return false
	}
	if !_asset_build_ensure_parent(output_path) {
		report_add_error(report, file_name, "path", "cannot create the preview image directory")
		return false
	}
	ok, write_err := png_write_file(output_path, image, allocator)
	if !ok {
		report_add_error(report, file_name, "path", png_write_error_string(write_err))
		return false
	}
	return true
}

@(private)
_rig_preview_name_is_safe :: proc(name: string) -> bool {
	if name == "" || name == "." || name == ".." {
		return false
	}
	if os.is_absolute_path(name) {
		return false
	}
	if strings.contains(name, "/") || strings.contains(name, "\\") {
		return false
	}
	return true
}

@(private)
_rig_preview_write_rig_assets :: proc(
	pack_dir, out_dir: string,
	manifest: ^Manifest,
	report: ^Report,
	allocator: runtime.Allocator,
) -> (
	err: Asset_Preview_Error,
	ok: bool,
) {
	for &asset in manifest.assets {
		if asset.kind != "json" {
			continue
		}
		if !vector_path_is_pack_relative(asset.path) {
			continue
		}
		full_path, join_err := os.join_path({pack_dir, asset.path}, context.temp_allocator)
		if join_err != nil {
			continue
		}
		looks_like_rig := strings.has_suffix(asset.path, ".rig.json")
		data, read_err := os.read_entire_file(full_path, context.temp_allocator)
		if read_err != nil {
			report_add_error(report, asset.path, "json", "cannot read the JSON file")
			return .Read_Failed, false
		}
		fields: map[string]json.Value
		if json.unmarshal(data, &fields, allocator = context.temp_allocator) != nil {
			if looks_like_rig {
				report_add_error(report, asset.path, "json", "compiled rig JSON is not valid")
				return .Invalid_Rig, false
			}
			continue
		}
		_, bones_found := fields["bones"]
		_, slots_found := fields["slots"]
		json.destroy_value(json.Object(fields), context.temp_allocator)
		if !bones_found && !slots_found && !looks_like_rig {
			continue
		}
		compiled, rig_err := _rig_compiled_parse_into(data, asset.path, report, allocator)
		if rig_err != .None {
			rig_compiled_destroy(&compiled, allocator)
			return .Invalid_Rig, false
		}
		poses_ok := rig_preview_write_poses(pack_dir, out_dir, &compiled, report, allocator)
		rig_compiled_destroy(&compiled, allocator)
		if !poses_ok {
			return .Invalid_Rig, false
		}
	}
	return .None, true
}

// _rig_preview_render_row draws one row of frames for one animation.
//
// frame_count cells hold times spread across the animation duration. The row
// shares one centered view scale and a dark background. A nil animation draws
// the rest pose. The caller owns the image and frees it with
// png_write_image_destroy.
@(private)
_rig_preview_render_row :: proc(
	rig: ^Rig_Compiled,
	atlas: RGBA_Image,
	animation: ^Rig_Compiled_Animation,
	frame_count: int,
	report: ^Report,
	allocator: runtime.Allocator,
) -> (
	sheet: RGBA_Image,
	ok: bool,
) {
	cell := RIG_PREVIEW_CELL_SIZE
	padding := RIG_PREVIEW_PADDING
	sheet_width := padding + frame_count * (cell + padding)
	sheet_height := padding + cell + padding
	created, create_err := png_write_image_create(sheet_width, sheet_height, allocator)
	if create_err != .None {
		report_add_error(report, "", "preview", png_write_error_string(create_err))
		return {}, false
	}
	defer if !ok {
		png_write_image_destroy(&created, allocator)
	}
	preview_fill(&created, RGBA_Pixel{12, 12, 18, 255})

	bounds := _rig_preview_union_bounds(rig, animation, frame_count)
	view_scale := f64(1)
	if bounds.ok && bounds.maximum.x > bounds.minimum.x && bounds.maximum.y > bounds.minimum.y {
		usable := f64(cell - 2 * padding)
		view_scale = min(
			usable / (bounds.maximum.x - bounds.minimum.x),
			usable / (bounds.maximum.y - bounds.minimum.y),
		)
		if view_scale > RIG_PREVIEW_MAX_VIEW_SCALE {
			view_scale = RIG_PREVIEW_MAX_VIEW_SCALE
		}
		if view_scale <= 0 {
			view_scale = 1
		}
	}
	center := Vec2{0, 0}
	if bounds.ok {
		center = Vec2 {
			(bounds.minimum.x + bounds.maximum.x) / 2,
			(bounds.minimum.y + bounds.maximum.y) / 2,
		}
	}

	for pose in 0 ..< frame_count {
		cell_x := padding + pose * (cell + padding)
		cell_y := padding
		preview_rect(&created, cell_x, cell_y, cell, cell, RGBA_Pixel{24, 24, 32, 255})
		preview_outline(&created, cell_x, cell_y, cell, cell, RGBA_Pixel{64, 64, 84, 255})
		time := _rig_preview_pose_time(animation, pose, frame_count)
		origin := Vec2 {
			f64(cell_x) + f64(cell) / 2 - center.x * view_scale,
			f64(cell_y) + f64(cell) / 2 - center.y * view_scale,
		}
		_rig_preview_draw_pose(
			&created,
			atlas,
			rig,
			animation,
			time,
			origin,
			view_scale,
			cell_x,
			cell_y,
			cell,
		)
	}
	ok = true
	return created, ok
}

@(private)
_rig_preview_union_bounds :: proc(
	rig: ^Rig_Compiled,
	animation: ^Rig_Compiled_Animation,
	frame_count: int,
) -> _Rig_Preview_Bounds {
	combined: _Rig_Preview_Bounds
	for pose in 0 ..< frame_count {
		time := _rig_preview_pose_time(animation, pose, frame_count)
		pose_bounds := _rig_preview_pose_bounds(rig, animation, time)
		if !pose_bounds.ok {
			continue
		}
		if !combined.ok {
			combined = pose_bounds
			continue
		}
		combined.minimum.x = min(combined.minimum.x, pose_bounds.minimum.x)
		combined.minimum.y = min(combined.minimum.y, pose_bounds.minimum.y)
		combined.maximum.x = max(combined.maximum.x, pose_bounds.maximum.x)
		combined.maximum.y = max(combined.maximum.y, pose_bounds.maximum.y)
	}
	return combined
}

@(private)
_rig_preview_pose_bounds :: proc(
	rig: ^Rig_Compiled,
	animation: ^Rig_Compiled_Animation,
	time: f64,
) -> _Rig_Preview_Bounds {
	result: _Rig_Preview_Bounds
	bones, bones_ok := _rig_preview_bone_worlds(rig, animation, time, context.temp_allocator)
	if !bones_ok {
		return result
	}
	defer delete(bones, context.temp_allocator)
	for slot in rig.slots {
		transform := _rig_preview_slot_transform(rig, bones, slot)
		corners := _rig_preview_slot_corners(transform)
		for corner in corners {
			if !result.ok {
				result.minimum = corner
				result.maximum = corner
				result.ok = true
				continue
			}
			result.minimum.x = min(result.minimum.x, corner.x)
			result.minimum.y = min(result.minimum.y, corner.y)
			result.maximum.x = max(result.maximum.x, corner.x)
			result.maximum.y = max(result.maximum.y, corner.y)
		}
	}
	return result
}

@(private)
_rig_preview_bone_worlds :: proc(
	rig: ^Rig_Compiled,
	animation: ^Rig_Compiled_Animation,
	time: f64,
	allocator: runtime.Allocator,
) -> (
	bones: []_Rig_Preview_Bone_World,
	ok: bool,
) {
	result, result_err := make([]_Rig_Preview_Bone_World, len(rig.bones), allocator)
	if result_err != nil {
		return nil, false
	}
	states, states_err := make([]u8, len(rig.bones), allocator)
	if states_err != nil {
		delete(result, allocator)
		return nil, false
	}
	defer delete(states, allocator)
	for index in 0 ..< len(rig.bones) {
		_rig_preview_bone_world(rig, animation, time, index, result, states)
	}
	return result, true
}

@(private)
_rig_preview_bone_world :: proc(
	rig: ^Rig_Compiled,
	animation: ^Rig_Compiled_Animation,
	time: f64,
	index: int,
	cache: []_Rig_Preview_Bone_World,
	states: []u8,
) -> _Rig_Preview_Bone_World {
	if states[index] == 2 {
		return cache[index]
	}
	bone := rig.bones[index]
	offset := Vec2{bone.offset[0], bone.offset[1]}
	rotation := bone.rotation
	scale := Vec2{bone.scale[0], bone.scale[1]}
	if animation != nil {
		for track in animation.tracks {
			if track.bone != index {
				continue
			}
			rotation += rig_sample_rotation(track.rotate, time)
			translation := rig_sample_translate(track.translate, time)
			offset.x += translation.x
			offset.y += translation.y
			track_scale := rig_sample_scale(track.scale, time)
			scale.x *= track_scale.x
			scale.y *= track_scale.y
			break
		}
	}
	result: _Rig_Preview_Bone_World
	if bone.parent >= 0 && bone.parent < len(rig.bones) {
		parent := _rig_preview_bone_world(rig, animation, time, bone.parent, cache, states)
		rotated := _rig_preview_rotate(
			Vec2{offset.x * parent.scale.x, offset.y * parent.scale.y},
			parent.rotation,
		)
		result.position = Vec2{parent.position.x + rotated.x, parent.position.y + rotated.y}
		result.rotation = parent.rotation + rotation
		result.scale = Vec2{parent.scale.x * scale.x, parent.scale.y * scale.y}
	} else {
		result.position = offset
		result.rotation = rotation
		result.scale = scale
	}
	cache[index] = result
	states[index] = 2
	return result
}

@(private)
_rig_preview_slot_transform :: proc(
	rig: ^Rig_Compiled,
	bones: []_Rig_Preview_Bone_World,
	slot: Rig_Compiled_Slot,
) -> _Rig_Preview_Slot_Transform {
	bone := bones[slot.bone]
	local := Vec2{slot.offset[0], slot.offset[1]}
	rotated := _rig_preview_rotate(
		Vec2{local.x * bone.scale.x, local.y * bone.scale.y},
		bone.rotation,
	)
	return _Rig_Preview_Slot_Transform {
		position = Vec2{bone.position.x + rotated.x, bone.position.y + rotated.y},
		rotation = bone.rotation + slot.rotation,
		scale = Vec2{bone.scale.x * slot.scale[0], bone.scale.y * slot.scale[1]},
		origin = Vec2{slot.tile.origin[0], slot.tile.origin[1]},
		source = slot.tile.source,
	}
}

@(private)
_rig_preview_slot_corners :: proc(transform: _Rig_Preview_Slot_Transform) -> [4]Vec2 {
	width := f64(transform.source[2])
	height := f64(transform.source[3])
	local := [4]Vec2{{0, 0}, {width, 0}, {0, height}, {width, height}}
	result: [4]Vec2
	for point, index in local {
		offset := Vec2 {
			(point.x - transform.origin.x) * transform.scale.x,
			(point.y - transform.origin.y) * transform.scale.y,
		}
		rotated := _rig_preview_rotate(offset, transform.rotation)
		result[index] = Vec2{transform.position.x + rotated.x, transform.position.y + rotated.y}
	}
	return result
}

@(private)
_rig_preview_draw_pose :: proc(
	sheet: ^RGBA_Image,
	atlas: RGBA_Image,
	rig: ^Rig_Compiled,
	animation: ^Rig_Compiled_Animation,
	time: f64,
	origin: Vec2,
	view_scale: f64,
	cell_x, cell_y, cell: int,
) {
	bones, bones_ok := _rig_preview_bone_worlds(rig, animation, time, context.temp_allocator)
	if !bones_ok {
		return
	}
	defer delete(bones, context.temp_allocator)
	source := atlas
	for slot in rig.slots {
		transform := _rig_preview_slot_transform(rig, bones, slot)
		if transform.scale.x == 0 || transform.scale.y == 0 {
			continue
		}
		for pixel_y in cell_y ..< cell_y + cell {
			for pixel_x in cell_x ..< cell_x + cell {
				rig_x := (f64(pixel_x) - origin.x) / view_scale
				rig_y := (f64(pixel_y) - origin.y) / view_scale
				local, inside := _rig_preview_local_pixel(transform, Vec2{rig_x, rig_y})
				if !inside {
					continue
				}
				source_x := transform.source[0] + int(math.floor(local.x))
				source_y := transform.source[1] + int(math.floor(local.y))
				color, color_ok := png_write_image_get(&source, source_x, source_y)
				if !color_ok || color[3] == 0 {
					continue
				}
				destination, destination_ok := png_write_image_get(sheet, pixel_x, pixel_y)
				if !destination_ok {
					continue
				}
				png_write_image_set(
					sheet,
					pixel_x,
					pixel_y,
					_rig_preview_blend(destination, color),
				)
			}
		}
	}
}

@(private)
_rig_preview_local_pixel :: proc(
	transform: _Rig_Preview_Slot_Transform,
	world: Vec2,
) -> (
	local: Vec2,
	inside: bool,
) {
	relative := Vec2{world.x - transform.position.x, world.y - transform.position.y}
	unrotated := _rig_preview_rotate(relative, -transform.rotation)
	tile_x := transform.origin.x + unrotated.x / transform.scale.x
	tile_y := transform.origin.y + unrotated.y / transform.scale.y
	if tile_x < 0 ||
	   tile_y < 0 ||
	   tile_x >= f64(transform.source[2]) ||
	   tile_y >= f64(transform.source[3]) {
		return {}, false
	}
	return Vec2{tile_x, tile_y}, true
}

@(private)
_rig_preview_rotate :: proc(vector: Vec2, degrees: f64) -> Vec2 {
	radians := degrees * math.PI / 180
	cosine := math.cos(radians)
	sine := math.sin(radians)
	return Vec2{vector.x * cosine - vector.y * sine, vector.x * sine + vector.y * cosine}
}

@(private)
_rig_preview_pose_time :: proc(animation: ^Rig_Compiled_Animation, index, count: int) -> f64 {
	if animation == nil || animation.duration <= 0 || count <= 1 {
		return 0
	}
	return animation.duration * f64(index) / f64(count - 1)
}

@(private)
_rig_preview_blend :: proc(destination, source: RGBA_Pixel) -> RGBA_Pixel {
	source_alpha := int(source[3])
	if source_alpha >= 255 {
		return source
	}
	if source_alpha == 0 {
		return destination
	}
	inverse := 255 - source_alpha
	return RGBA_Pixel {
		u8((int(source[0]) * source_alpha + int(destination[0]) * inverse) / 255),
		u8((int(source[1]) * source_alpha + int(destination[1]) * inverse) / 255),
		u8((int(source[2]) * source_alpha + int(destination[2]) * inverse) / 255),
		u8(source_alpha + (int(destination[3]) * inverse) / 255),
	}
}
