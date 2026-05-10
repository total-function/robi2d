package engine

import k2 "../vendor/karl2d"

Rect :: k2.Rect

rect_is_overlapping :: proc(rect_a: Rect, rect_b: Rect) -> bool {
	return k2.rect_overlapping(rect_a, rect_b)
}

rect_overlap :: proc(rect_a: Rect, rect_b: Rect) -> (rect: Rect, found: bool) {
	return k2.rect_overlap(rect_a, rect_b)
}

rect_is_point_in :: proc(point: Vec2, rect: Rect) -> bool {
	return k2.point_in_rect(point, rect)
}

rect_middle_point :: proc(rect: Rect) -> Vec2 {
	return k2.rect_middle(rect)
}

rect_top_left_point :: proc(rect: Rect) -> Vec2 {
	return k2.rect_top_left(rect)
}

rect_top_middle_point :: proc(rect: Rect) -> Vec2 {
	return k2.rect_top_middle(rect)
}

rect_top_right_point :: proc(rect: Rect) -> Vec2 {
	return k2.rect_top_right(rect)
}

rect_bottom_left_point :: proc(rect: Rect) -> Vec2 {
	return k2.rect_bottom_left(rect)
}

rect_bottom_middle_point :: proc(rect: Rect) -> Vec2 {
	return k2.rect_bottom_middle(rect)
}

rect_bottom_right_point :: proc(rect: Rect) -> Vec2 {
	return k2.rect_bottom_right(rect)
}

rect_create :: proc(position: Vec2, size: Vec2) -> Rect {
	return k2.rect_from_pos_size(position, size)
}

rect_shrink :: proc(rect: Rect, width: f32, height: f32) -> Rect {
	return k2.rect_shrink(rect, width, height)
}

rect_expand :: proc(rect: Rect, width: f32, height: f32) -> Rect {
	return k2.rect_expand(rect, width, height)
}

rect_cut_top :: proc(rect_remaining: ^Rect, height: f32, margin: f32) -> (rect_cut_off: Rect) {
	return k2.rect_cut_top(rect_remaining, height, margin)
}

rect_cut_bottom :: proc(rect_remaining: ^Rect, height: f32, margin: f32) -> (rect_cut_off: Rect) {
	return k2.rect_cut_bottom(rect_remaining, height, margin)
}

rect_cut_left :: proc(rect_remaining: ^Rect, width: f32, margin: f32) -> (rect_cut_off: Rect) {
	return k2.rect_cut_left(rect_remaining, width, margin)
}

rect_cut_right :: proc(rect_remaining: ^Rect, width: f32, margin: f32) -> (rect_cut_off: Rect) {
	return k2.rect_cut_right(rect_remaining, width, margin)
}
