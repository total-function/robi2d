package engine

import k2 "../vendor/karl2d"

// Rect is an axis-aligned rectangle in pixels. x and y are the top-left corner;
// w and h are the size.
Rect :: k2.Rect

// rect_is_overlapping returns true when the two rectangles share area. Edges
// that only touch do not count.
rect_is_overlapping :: proc(rect_a: Rect, rect_b: Rect) -> bool {
	return k2.rect_overlapping(rect_a, rect_b)
}

// rect_overlap returns the shared rectangle. It returns false when the
// rectangles do not overlap.
rect_overlap :: proc(rect_a: Rect, rect_b: Rect) -> (rect: Rect, found: bool) {
	return k2.rect_overlap(rect_a, rect_b)
}

// rect_is_point_in returns true when point is inside rect. The top and left
// edges count; the bottom and right edges do not.
rect_is_point_in :: proc(point: Vec2, rect: Rect) -> bool {
	return k2.point_in_rect(point, rect)
}

// rect_middle_point returns the center of the rectangle.
rect_middle_point :: proc(rect: Rect) -> Vec2 {
	return k2.rect_middle(rect)
}

// rect_top_left_point returns the top-left corner.
rect_top_left_point :: proc(rect: Rect) -> Vec2 {
	return k2.rect_top_left(rect)
}

// rect_top_middle_point returns the middle of the top edge.
rect_top_middle_point :: proc(rect: Rect) -> Vec2 {
	return k2.rect_top_middle(rect)
}

// rect_left_middle_point returns the middle of the left edge.
rect_left_middle_point :: proc(rect: Rect) -> Vec2 {
	return k2.rect_left_middle(rect)
}

// rect_right_middle_point returns the middle of the right edge.
rect_right_middle_point :: proc(rect: Rect) -> Vec2 {
	return k2.rect_right_middle(rect)
}

// rect_top_right_point returns the top-right corner.
rect_top_right_point :: proc(rect: Rect) -> Vec2 {
	return k2.rect_top_right(rect)
}

// rect_bottom_left_point returns the bottom-left corner.
rect_bottom_left_point :: proc(rect: Rect) -> Vec2 {
	return k2.rect_bottom_left(rect)
}

// rect_bottom_middle_point returns the middle of the bottom edge.
rect_bottom_middle_point :: proc(rect: Rect) -> Vec2 {
	return k2.rect_bottom_middle(rect)
}

// rect_bottom_right_point returns the bottom-right corner.
rect_bottom_right_point :: proc(rect: Rect) -> Vec2 {
	return k2.rect_bottom_right(rect)
}

// rect_create builds a rectangle from its top-left position and size.
rect_create :: proc(position: Vec2, size: Vec2) -> Rect {
	return k2.rect_from_pos_size(position, size)
}

// rect_shrink moves each edge inward by width pixels horizontally and height
// pixels vertically.
rect_shrink :: proc(rect: Rect, width: f32, height: f32) -> Rect {
	return k2.rect_shrink(rect, width, height)
}

// rect_expand moves each edge outward by width pixels horizontally and height
// pixels vertically.
rect_expand :: proc(rect: Rect, width: f32, height: f32) -> Rect {
	return k2.rect_expand(rect, width, height)
}

// rect_cut_top removes height pixels from the top of rect_remaining and returns
// the removed part. margin leaves a gap above the cut part.
rect_cut_top :: proc(rect_remaining: ^Rect, height: f32, margin: f32) -> (rect_cut_off: Rect) {
	return k2.rect_cut_top(rect_remaining, height, margin)
}

// rect_cut_bottom removes height pixels from the bottom of rect_remaining and
// returns the removed part. margin leaves a gap below the cut part.
rect_cut_bottom :: proc(rect_remaining: ^Rect, height: f32, margin: f32) -> (rect_cut_off: Rect) {
	return k2.rect_cut_bottom(rect_remaining, height, margin)
}

// rect_cut_left removes width pixels from the left of rect_remaining and returns
// the removed part. margin leaves a gap left of the cut part.
rect_cut_left :: proc(rect_remaining: ^Rect, width: f32, margin: f32) -> (rect_cut_off: Rect) {
	return k2.rect_cut_left(rect_remaining, width, margin)
}

// rect_cut_right removes width pixels from the right of rect_remaining and
// returns the removed part. margin leaves a gap right of the cut part.
rect_cut_right :: proc(rect_remaining: ^Rect, width: f32, margin: f32) -> (rect_cut_off: Rect) {
	return k2.rect_cut_right(rect_remaining, width, margin)
}

// rect_from_min_max builds a rectangle from two opposite corners. The corners
// may be in any order, so a negative size becomes a positive one.
rect_from_min_max :: proc(corner_a, corner_b: Vec2) -> Rect {
	min_x := min(corner_a.x, corner_b.x)
	min_y := min(corner_a.y, corner_b.y)
	max_x := max(corner_a.x, corner_b.x)
	max_y := max(corner_a.y, corner_b.y)
	return {min_x, min_y, max_x - min_x, max_y - min_y}
}

// rect_from_center_size builds a rectangle from its center and size.
rect_from_center_size :: proc(center: Vec2, size: Vec2) -> Rect {
	return {center.x - size.x / 2, center.y - size.y / 2, size.x, size.y}
}

// rect_union returns the smallest rectangle that contains both inputs.
rect_union :: proc(rect_a, rect_b: Rect) -> Rect {
	a := _rect_normalized(rect_a)
	b := _rect_normalized(rect_b)
	min_x := min(a.x, b.x)
	min_y := min(a.y, b.y)
	max_x := max(a.x + a.w, b.x + b.w)
	max_y := max(a.y + a.h, b.y + b.h)
	return {min_x, min_y, max_x - min_x, max_y - min_y}
}

// rect_contains_rect returns true when `inner` is fully inside `outer`.
// Touching edges count as inside.
rect_contains_rect :: proc(outer, inner: Rect) -> bool {
	outer_rect := _rect_normalized(outer)
	inner_rect := _rect_normalized(inner)
	return(
		inner_rect.x >= outer_rect.x &&
		inner_rect.y >= outer_rect.y &&
		inner_rect.x + inner_rect.w <= outer_rect.x + outer_rect.w &&
		inner_rect.y + inner_rect.h <= outer_rect.y + outer_rect.h \
	)
}

// rect_expanded_to_contain_point grows the rectangle just enough to include
// `point`. A point already inside leaves the rectangle unchanged.
rect_expanded_to_contain_point :: proc(rect: Rect, point: Vec2) -> Rect {
	normalized := _rect_normalized(rect)
	min_x := min(normalized.x, point.x)
	min_y := min(normalized.y, point.y)
	max_x := max(normalized.x + normalized.w, point.x)
	max_y := max(normalized.y + normalized.h, point.y)
	return {min_x, min_y, max_x - min_x, max_y - min_y}
}

// Rect_Split_Direction selects how rect_split divides a rectangle.
Rect_Split_Direction :: enum {
	// Vertical cuts left and right parts.
	Vertical,
	// Horizontal cuts top and bottom parts.
	Horizontal,
}

// rect_split cuts a rectangle in two at `ratio` from 0 to 1. A vertical split
// gives a left and a right part. A horizontal split gives a top and a bottom
// part. The ratio is clamped, so either part can have zero size.
rect_split :: proc(
	rect: Rect,
	ratio: f32,
	direction := Rect_Split_Direction.Vertical,
) -> (
	first: Rect,
	second: Rect,
) {
	normalized := _rect_normalized(rect)
	clamped_ratio := clamp(ratio, 0, 1)
	switch direction {
	case .Vertical:
		first_width := normalized.w * clamped_ratio
		first = {normalized.x, normalized.y, first_width, normalized.h}
		second = {
			normalized.x + first_width,
			normalized.y,
			normalized.w - first_width,
			normalized.h,
		}
	case .Horizontal:
		first_height := normalized.h * clamped_ratio
		first = {normalized.x, normalized.y, normalized.w, first_height}
		second = {
			normalized.x,
			normalized.y + first_height,
			normalized.w,
			normalized.h - first_height,
		}
	}
	return first, second
}

@(private)
_rect_normalized :: proc(rect: Rect) -> Rect {
	x := rect.x
	y := rect.y
	w := rect.w
	h := rect.h
	if w < 0 {
		x += w
		w = -w
	}
	if h < 0 {
		y += h
		h = -h
	}
	return {x, y, w, h}
}
