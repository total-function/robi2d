package assetlib

import "core:slice"

// Atlas_Entry describes one image that should go into an atlas.
//
// name is the unique lookup name for the image. width and height are the image
// size in pixels and must be positive.
Atlas_Entry :: struct {
	name:   string,
	width:  int,
	height: int,
}

// Atlas_Placement is one packed image position in an atlas.
//
// x and y are the top-left corner in atlas pixels. width and height are the
// image size and match the matching Atlas_Entry.
Atlas_Placement :: struct {
	name:   string,
	x:      int,
	y:      int,
	width:  int,
	height: int,
}

// Atlas_Pack_Result is the output of atlas_build_pack.
//
// placements is sorted by height descending, then by name. width and height
// are the smallest atlas that holds every placement plus the configured
// padding. Empty input gives a 1x1 result with no placements.
Atlas_Pack_Result :: struct {
	placements: []Atlas_Placement,
	width:      int,
	height:     int,
}

// Atlas_Error names a recoverable atlas pack or compose failure.
Atlas_Error :: enum {
	None,
	Invalid_Entry,
	Invalid_Padding,
	Invalid_Max_Size,
	Entry_Too_Large,
	Overflow,
	Duplicate_Name,
	Count_Mismatch,
	Name_Mismatch,
	Size_Mismatch,
	Invalid_Result,
	Allocation_Failed,
}

// atlas_build_error_string returns a short message for an atlas error.
atlas_build_error_string :: proc(err: Atlas_Error) -> string {
	switch err {
	case .None:
		return "none"
	case .Invalid_Entry:
		return "atlas entry has a non-positive size"
	case .Invalid_Padding:
		return "atlas padding is negative"
	case .Invalid_Max_Size:
		return "atlas maximum size is not positive or leaves no usable area"
	case .Entry_Too_Large:
		return "atlas entry is larger than the usable atlas area"
	case .Overflow:
		return "atlas entries do not fit in the maximum atlas size"
	case .Duplicate_Name:
		return "atlas entry name appears more than once"
	case .Count_Mismatch:
		return "atlas image, name, and placement counts differ"
	case .Name_Mismatch:
		return "atlas image name does not match a placement"
	case .Size_Mismatch:
		return "atlas image size does not match its placement"
	case .Invalid_Result:
		return "atlas pack result is not usable"
	case .Allocation_Failed:
		return "allocation failed"
	}
	return "unknown atlas error"
}

// atlas_build_pack places entries with a deterministic shelf packer.
//
// Entries are sorted by height descending, then by name ascending. Each shelf
// is filled left to right. A new shelf starts at the left edge when the next
// entry would cross the right padding. padding is used around the atlas border
// and between entries. The result width and height cover the used area only,
// so they can be smaller than max_width and max_height.
//
// The call rejects non-positive entry sizes and maximum sizes, a negative
// padding, duplicate names, entries larger than the usable area, and input
// that does not fit. The caller owns result.placements and frees it with the
// same allocator.
atlas_build_pack :: proc(
	entries: []Atlas_Entry,
	max_width, max_height, padding: int,
	allocator := context.allocator,
) -> (
	result: Atlas_Pack_Result,
	err: Atlas_Error,
) {
	if padding < 0 {
		return {}, .Invalid_Padding
	}
	if max_width <= 0 || max_height <= 0 {
		return {}, .Invalid_Max_Size
	}
	usable_width := max_width - padding * 2
	usable_height := max_height - padding * 2
	if usable_width <= 0 || usable_height <= 0 {
		return {}, .Invalid_Max_Size
	}
	for entry in entries {
		if entry.width <= 0 || entry.height <= 0 {
			return {}, .Invalid_Entry
		}
	}

	seen, seen_err := make(map[string]bool, len(entries), context.temp_allocator)
	if seen_err != nil {
		return {}, .Allocation_Failed
	}
	defer delete(seen)
	for entry in entries {
		if seen[entry.name] {
			return {}, .Duplicate_Name
		}
		seen[entry.name] = true
	}

	order, order_err := make([]Atlas_Entry, len(entries), context.temp_allocator)
	if order_err != nil {
		return {}, .Allocation_Failed
	}
	defer delete(order, context.temp_allocator)
	copy(order, entries)
	slice.stable_sort_by(order, proc(left, right: Atlas_Entry) -> bool {
		if left.height != right.height {
			return left.height > right.height
		}
		return left.name < right.name
	})

	placements, placements_err := make([]Atlas_Placement, len(order), allocator)
	if placements_err != nil {
		return {}, .Allocation_Failed
	}
	defer if err != .None {
		delete(placements, allocator)
	}

	cursor_x := padding
	cursor_y := padding
	shelf_height := 0
	for entry, index in order {
		if entry.width > usable_width || entry.height > usable_height {
			return {}, .Entry_Too_Large
		}
		if cursor_x > padding && cursor_x + entry.width + padding > max_width {
			cursor_y += shelf_height + padding
			cursor_x = padding
			shelf_height = 0
		}
		if cursor_y + entry.height + padding > max_height {
			return {}, .Overflow
		}
		placements[index] = Atlas_Placement {
			name   = entry.name,
			x      = cursor_x,
			y      = cursor_y,
			width  = entry.width,
			height = entry.height,
		}
		cursor_x += entry.width + padding
		shelf_height = max(shelf_height, entry.height)
	}

	result.placements = placements
	if len(placements) == 0 {
		result.width = 1
		result.height = 1
		return result, .None
	}

	used_width := 0
	used_height := 0
	for placement in placements {
		used_width = max(used_width, placement.x + placement.width)
		used_height = max(used_height, placement.y + placement.height)
	}
	result.width = max(1, used_width + padding)
	result.height = max(1, used_height + padding)
	return result, .None
}

// atlas_build_compose copies images into one atlas at their packed positions.
//
// names holds the lookup name for each image. Every name must match one
// placement and every placement must have one image. result is expected to come
// from atlas_build_pack. The call rejects out-of-bounds placements. It does not
// reject overlaps; a later placement overwrites an earlier one. Source pixels
// are copied as they are, with no alpha blending, so the untouched padding stays
// fully transparent. The caller owns the atlas and frees it with
// png_write_image_destroy, using the same allocator.
atlas_build_compose :: proc(
	images: []RGBA_Image,
	names: []string,
	result: Atlas_Pack_Result,
	allocator := context.allocator,
) -> (
	atlas: RGBA_Image,
	err: Atlas_Error,
) {
	if len(images) != len(names) || len(images) != len(result.placements) {
		return {}, .Count_Mismatch
	}
	if result.width <= 0 || result.height <= 0 {
		return {}, .Invalid_Result
	}

	by_name, by_name_err := make(map[string]int, len(names), context.temp_allocator)
	if by_name_err != nil {
		return {}, .Allocation_Failed
	}
	defer delete(by_name)
	for name, index in names {
		if _, duplicate := by_name[name]; duplicate {
			return {}, .Duplicate_Name
		}
		by_name[name] = index
	}

	created, create_err := png_write_image_create(result.width, result.height, allocator)
	if create_err != .None {
		if create_err == .Allocation_Failed {
			return {}, .Allocation_Failed
		}
		return {}, .Invalid_Result
	}
	defer if err != .None {
		png_write_image_destroy(&created, allocator)
	}

	for placement in result.placements {
		if placement.x < 0 ||
		   placement.y < 0 ||
		   placement.width <= 0 ||
		   placement.height <= 0 ||
		   placement.x + placement.width > result.width ||
		   placement.y + placement.height > result.height {
			return {}, .Invalid_Result
		}
		index, found := by_name[placement.name]
		if !found {
			return {}, .Name_Mismatch
		}
		image := images[index]
		if image.width != placement.width || image.height != placement.height {
			return {}, .Size_Mismatch
		}
		if len(image.pixels) != image.width * image.height * 4 {
			return {}, .Size_Mismatch
		}
		source_stride := image.width * 4
		atlas_stride := result.width * 4
		for row in 0 ..< image.height {
			source_start := row * source_stride
			atlas_start := (placement.y + row) * atlas_stride + placement.x * 4
			copy(
				created.pixels[atlas_start:atlas_start + source_stride],
				image.pixels[source_start:source_start + source_stride],
			)
		}
	}

	atlas = created
	return atlas, .None
}
