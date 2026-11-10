package assetlib

import "core:math"
import "core:slice"

// RASTER_DEFAULT_VERTICAL_SAMPLES is the sub-scanline count used when
// Raster_Options.vertical_samples is zero.
RASTER_DEFAULT_VERTICAL_SAMPLES :: 8

// RASTER_MAX_VERTICAL_SAMPLES caps the sub-scanline count so the coverage
// accumulator stays in a small integer range.
RASTER_MAX_VERTICAL_SAMPLES :: 64

// Raster_Fill_Kind selects how a shape paints its filled area.
Raster_Fill_Kind :: enum {
	Solid,
	Linear,
	Radial,
}

// Raster_Fill describes a solid or gradient fill.
//
// For Solid, color is used. For Linear, color runs at from and color2 at to.
// For Radial, color is at from and color2 at distance radius. Gradient values
// are clamped to the end colors. A degenerate gradient uses color everywhere:
// a linear fill with from equal to to, and a radial fill with radius zero or
// less.
Raster_Fill :: struct {
	kind:   Raster_Fill_Kind,
	color:  RGBA_Pixel,
	color2: RGBA_Pixel,
	from:   Vec2,
	to:     Vec2,
	radius: f64,
}

// Raster_Shape is one filled group of polygons.
//
// polygons is borrowed and must outlive the raster_render call. Every polygon
// is implicitly closed. winding selects the fill rule across all polygons in
// the shape. opacity is 255 for fully opaque and 0 for invisible. fill is
// required; the zero fill is transparent black.
Raster_Shape :: struct {
	polygons: []Polyline,
	fill:     Raster_Fill,
	winding:  Winding,
	opacity:  u8,
}

// Raster_Options controls raster quality.
//
// vertical_samples is the number of sub-scanlines per pixel row. Zero uses
// RASTER_DEFAULT_VERTICAL_SAMPLES. The valid range is 1 to
// RASTER_MAX_VERTICAL_SAMPLES.
Raster_Options :: struct {
	vertical_samples: int,
}

// Raster_Error names a recoverable rasterization failure.
Raster_Error :: enum {
	None,
	Invalid_Dimensions,
	Invalid_Options,
	Invalid_Shape,
	Invalid_Fill,
	Allocation_Failed,
}

// raster_error_string returns a short message for a raster error.
raster_error_string :: proc(err: Raster_Error) -> string {
	switch err {
	case .None:
		return "none"
	case .Invalid_Dimensions:
		return "invalid raster dimensions"
	case .Invalid_Options:
		return "invalid raster options"
	case .Invalid_Shape:
		return "shape contains a non-finite point"
	case .Invalid_Fill:
		return "invalid raster fill"
	case .Allocation_Failed:
		return "allocation failed"
	}
	return "unknown raster error"
}

// raster_render draws shapes into a new transparent image.
//
// The rasterizer uses integer scanline coverage: vertical sub-scanlines plus
// exact horizontal span coverage. The same shapes and options produce the same
// pixels on every run. Cost grows with the covered rows and the sub-scanline
// count. The caller owns the image and frees it with png_write_image_destroy,
// using the same allocator.
raster_render :: proc(
	shapes: []Raster_Shape,
	width, height: int,
	options := Raster_Options{},
	allocator := context.allocator,
) -> (
	image: RGBA_Image,
	err: Raster_Error,
) {
	samples := options.vertical_samples
	if samples == 0 {
		samples = RASTER_DEFAULT_VERTICAL_SAMPLES
	}
	if samples < 0 || samples > RASTER_MAX_VERTICAL_SAMPLES {
		return {}, .Invalid_Options
	}

	created, create_err := png_write_image_create(width, height, allocator)
	if create_err != .None {
		if create_err == .Allocation_Failed {
			return {}, .Allocation_Failed
		}
		return {}, .Invalid_Dimensions
	}

	row_coverage, coverage_err := make([]i32, width, allocator)
	if coverage_err != nil {
		png_write_image_destroy(&created, allocator)
		return {}, .Allocation_Failed
	}
	defer delete(row_coverage, allocator)

	edges, edges_err := make([dynamic]_Raster_Edge, 0, 64, allocator)
	if edges_err != nil {
		png_write_image_destroy(&created, allocator)
		return {}, .Allocation_Failed
	}
	defer delete(edges)

	active, active_err := make([dynamic]int, 0, 64, allocator)
	if active_err != nil {
		png_write_image_destroy(&created, allocator)
		return {}, .Allocation_Failed
	}
	defer delete(active)

	crossings, crossings_err := make([dynamic]_Raster_Crossing, 0, 64, allocator)
	if crossings_err != nil {
		png_write_image_destroy(&created, allocator)
		return {}, .Allocation_Failed
	}
	defer delete(crossings)

	denominator := samples * 256
	for shape in shapes {
		if !_raster_fill_valid(shape.fill) {
			png_write_image_destroy(&created, allocator)
			return {}, .Invalid_Fill
		}
		if !_raster_shape_points_finite(shape.polygons) {
			png_write_image_destroy(&created, allocator)
			return {}, .Invalid_Shape
		}
		if shape.opacity == 0 || len(shape.polygons) == 0 {
			continue
		}

		clear(&edges)
		min_row := height
		max_row := 0
		for polyline in shape.polygons {
			count := len(polyline.points)
			if count < 2 {
				continue
			}
			for index in 0 ..< count {
				start := polyline.points[index]
				end := polyline.points[(index + 1) % count]
				added, top_row, bottom_row := _raster_add_edge(&edges, start, end, width, height)
				if !added {
					png_write_image_destroy(&created, allocator)
					return {}, .Allocation_Failed
				}
				if top_row < bottom_row {
					min_row = min(min_row, top_row)
					max_row = max(max_row, bottom_row)
				}
			}
		}
		if len(edges) == 0 {
			continue
		}
		slice.stable_sort_by(edges[:], _raster_edge_less)
		min_row = max(0, min_row)
		max_row = min(height, max_row)
		if min_row >= max_row {
			continue
		}

		clear(&active)
		next_edge := 0
		for y in min_row ..< max_row {
			for &value in row_coverage {
				value = 0
			}
			row_top := i64(y) * 256
			row_bottom := i64(y + 1) * 256

			active_count := 0
			for index in 0 ..< len(active) {
				edge_index := active[index]
				if edges[edge_index].bottom > row_top {
					active[active_count] = edge_index
					active_count += 1
				}
			}
			if resize_err := resize(&active, active_count); resize_err != nil {
				png_write_image_destroy(&created, allocator)
				return {}, .Allocation_Failed
			}
			for next_edge < len(edges) && edges[next_edge].top < row_bottom {
				if edges[next_edge].bottom > row_top {
					if _, append_err := append(&active, next_edge); append_err != nil {
						png_write_image_destroy(&created, allocator)
						return {}, .Allocation_Failed
					}
				}
				next_edge += 1
			}

			for sample in 0 ..< samples {
				sample_y := row_top + (i64(2 * sample + 1) * 256) / i64(2 * samples)
				clear(&crossings)
				for edge_index in active {
					edge := edges[edge_index]
					if sample_y < edge.top || sample_y >= edge.bottom {
						continue
					}
					x_numerator := i128(sample_y - edge.y0) * i128(edge.x1 - edge.x0)
					x_denominator := i128(edge.y1 - edge.y0)
					x_fixed := i64(i128(edge.x0) + x_numerator / x_denominator)
					if _, append_err := append(
						&crossings,
						_Raster_Crossing{x = x_fixed, winding = edge.winding},
					); append_err != nil {
						png_write_image_destroy(&created, allocator)
						return {}, .Allocation_Failed
					}
				}
				if len(crossings) < 2 {
					continue
				}
				_raster_sort_crossings(crossings[:])
				if shape.winding == .Even_Odd {
					_raster_accumulate_even_odd(row_coverage, crossings[:], width)
				} else {
					_raster_accumulate_non_zero(row_coverage, crossings[:], width)
				}
			}

			for x in 0 ..< width {
				coverage := int(row_coverage[x])
				if coverage <= 0 {
					continue
				}
				color := _raster_fill_color(shape.fill, f64(x) + 0.5, f64(y) + 0.5)
				_raster_blend_pixel(
					&created,
					x,
					y,
					color,
					coverage,
					denominator,
					int(shape.opacity),
				)
			}
		}
	}

	return created, .None
}

@(private)
_Raster_Edge :: struct {
	x0:      i64,
	y0:      i64,
	x1:      i64,
	y1:      i64,
	top:     i64,
	bottom:  i64,
	winding: i32,
}

@(private)
_Raster_Crossing :: struct {
	x:       i64,
	winding: i32,
}

@(private)
_raster_edge_less :: proc(a, b: _Raster_Edge) -> bool {
	return a.top < b.top
}

@(private)
_raster_fill_valid :: proc(fill: Raster_Fill) -> bool {
	switch fill.kind {
	case .Solid:
		return true
	case .Linear, .Radial:
		return(
			_geom_is_finite(fill.from.x) &&
			_geom_is_finite(fill.from.y) &&
			_geom_is_finite(fill.to.x) &&
			_geom_is_finite(fill.to.y) &&
			_geom_is_finite(fill.radius) \
		)
	}
	return false
}

@(private)
_raster_shape_points_finite :: proc(polygons: []Polyline) -> bool {
	for polyline in polygons {
		for point in polyline.points {
			if !_geom_is_finite(point.x) || !_geom_is_finite(point.y) {
				return false
			}
		}
	}
	return true
}

@(private)
_raster_to_fixed :: proc(value: f64) -> i64 {
	if !_geom_is_finite(value) {
		return 0
	}
	// Clamp far outside the image. The clip step handles the real bounds.
	LIMIT :: 10_000_000.0
	clamped := clamp(value, -LIMIT, LIMIT)
	return i64(math.floor(clamped * 256 + 0.5))
}

@(private)
_raster_add_edge :: proc(
	edges: ^[dynamic]_Raster_Edge,
	start, end: Vec2,
	width, height: int,
) -> (
	added: bool,
	top_row: int,
	bottom_row: int,
) {
	y0 := _raster_to_fixed(start.y)
	y1 := _raster_to_fixed(end.y)
	if y0 == y1 {
		return true, 0, 0
	}
	top := min(y0, y1)
	bottom := max(y0, y1)
	height_fixed := i64(height) * 256
	if bottom <= 0 || top >= height_fixed {
		return true, 0, 0
	}
	x0 := _raster_to_fixed(start.x)
	x1 := _raster_to_fixed(end.x)
	top_row = int(max(i64(0), top) / 256)
	bottom_row = int((min(bottom, height_fixed) + 255) / 256)
	if top_row >= bottom_row {
		return true, 0, 0
	}
	winding := i32(1)
	if y1 < y0 {
		winding = -1
	}
	edge := _Raster_Edge {
		x0      = x0,
		y0      = y0,
		x1      = x1,
		y1      = y1,
		top     = top,
		bottom  = bottom,
		winding = winding,
	}
	if _, append_err := append(edges, edge); append_err != nil {
		return false, 0, 0
	}
	return true, top_row, bottom_row
}

@(private)
_raster_sort_crossings :: proc(crossings: []_Raster_Crossing) {
	for index in 1 ..< len(crossings) {
		current := crossings[index]
		position := index
		for position > 0 && crossings[position - 1].x > current.x {
			crossings[position] = crossings[position - 1]
			position -= 1
		}
		crossings[position] = current
	}
}

@(private)
_raster_add_span :: proc(coverage: []i32, start, end: i64, width: int) {
	left := max(start, i64(0))
	right := min(end, i64(width) * 256)
	if right <= left {
		return
	}
	first_pixel := int(left / 256)
	last_pixel := int((right + 255) / 256)
	if last_pixel > width {
		last_pixel = width
	}
	for x in first_pixel ..< last_pixel {
		pixel_left := max(left, i64(x) * 256)
		pixel_right := min(right, i64(x + 1) * 256)
		if pixel_right > pixel_left {
			coverage[x] += i32(pixel_right - pixel_left)
		}
	}
}

@(private)
_raster_accumulate_even_odd :: proc(coverage: []i32, crossings: []_Raster_Crossing, width: int) {
	inside := false
	start: i64
	for crossing in crossings {
		if !inside {
			start = crossing.x
			inside = true
		} else {
			_raster_add_span(coverage, start, crossing.x, width)
			inside = false
		}
	}
}

@(private)
_raster_accumulate_non_zero :: proc(coverage: []i32, crossings: []_Raster_Crossing, width: int) {
	winding := i32(0)
	start: i64
	for crossing in crossings {
		was_inside := winding != 0
		winding += crossing.winding
		is_inside := winding != 0
		if !was_inside && is_inside {
			start = crossing.x
		} else if was_inside && !is_inside {
			_raster_add_span(coverage, start, crossing.x, width)
		}
	}
}

@(private)
_raster_lerp_channel :: proc(first, second: u8, amount: int) -> u8 {
	value := (int(first) * (255 - amount) + int(second) * amount + 127) / 255
	return u8(clamp(value, 0, 255))
}

@(private)
_raster_lerp_color :: proc(first, second: RGBA_Pixel, amount: int) -> RGBA_Pixel {
	return RGBA_Pixel {
		_raster_lerp_channel(first[0], second[0], amount),
		_raster_lerp_channel(first[1], second[1], amount),
		_raster_lerp_channel(first[2], second[2], amount),
		_raster_lerp_channel(first[3], second[3], amount),
	}
}

@(private)
_raster_fill_color :: proc(fill: Raster_Fill, x, y: f64) -> RGBA_Pixel {
	switch fill.kind {
	case .Solid:
		return fill.color
	case .Linear:
		delta_x := fill.to.x - fill.from.x
		delta_y := fill.to.y - fill.from.y
		length_squared := delta_x * delta_x + delta_y * delta_y
		if length_squared <= 0 {
			return fill.color
		}
		amount := ((x - fill.from.x) * delta_x + (y - fill.from.y) * delta_y) / length_squared
		return _raster_lerp_color(fill.color, fill.color2, _raster_color_amount(amount))
	case .Radial:
		if fill.radius <= 0 {
			return fill.color
		}
		distance := math.hypot(x - fill.from.x, y - fill.from.y)
		return _raster_lerp_color(
			fill.color,
			fill.color2,
			_raster_color_amount(distance / fill.radius),
		)
	}
	return fill.color
}

@(private)
_raster_color_amount :: proc(value: f64) -> int {
	clamped := clamp(value, f64(0), f64(1))
	return int(math.floor(clamped * 255 + 0.5))
}

@(private)
_raster_blend_pixel :: proc(
	image: ^RGBA_Image,
	x, y: int,
	color: RGBA_Pixel,
	coverage, denominator, opacity: int,
) {
	coverage_8 := (coverage * 255 + denominator / 2) / denominator
	if coverage_8 <= 0 {
		return
	}
	source_alpha := (int(color[3]) * opacity * coverage_8 + 127) / (255 * 255)
	if source_alpha <= 0 {
		return
	}
	index := (y * image.width + x) * 4
	destination_alpha := int(image.pixels[index + 3])
	destination_weight := destination_alpha * (255 - source_alpha)
	weight_sum := source_alpha * 255 + destination_weight
	if weight_sum <= 0 {
		return
	}
	red :=
		(int(color[0]) * source_alpha * 255 +
			int(image.pixels[index + 0]) * destination_weight +
			weight_sum / 2) /
		weight_sum
	green :=
		(int(color[1]) * source_alpha * 255 +
			int(image.pixels[index + 1]) * destination_weight +
			weight_sum / 2) /
		weight_sum
	blue :=
		(int(color[2]) * source_alpha * 255 +
			int(image.pixels[index + 2]) * destination_weight +
			weight_sum / 2) /
		weight_sum
	alpha := (source_alpha * 255 + destination_weight + 127) / 255
	image.pixels[index + 0] = u8(clamp(red, 0, 255))
	image.pixels[index + 1] = u8(clamp(green, 0, 255))
	image.pixels[index + 2] = u8(clamp(blue, 0, 255))
	image.pixels[index + 3] = u8(clamp(alpha, 0, 255))
}
