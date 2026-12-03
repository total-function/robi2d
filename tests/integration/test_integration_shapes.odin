package tests_integration

import "core:testing"

import under_test "../../engine"

@(private)
_expect_different_vertices :: proc(t: ^testing.T, first, second: []u8, label: string) {
	testing.expectf(t, len(first) > 0, "%s produced no vertices", label)
	testing.expectf(t, len(second) > 0, "%s produced no vertices", label)
	if len(first) != len(second) {
		return
	}
	for index in 0 ..< len(first) {
		if first[index] != second[index] {
			return
		}
	}
	testing.expectf(t, false, "%s produced the same vertices", label)
}

@(test)
shapes_draw_rectangle_outline_reaches_all_placements :: proc(t: ^testing.T) {
	// Given a fake renderer and an outline for each placement
	_setup_draw_options_fake()
	defer _free_draw_options_fake()
	defer under_test.draw_flush()
	rect := under_test.Rect{10, 20, 80, 40}
	inside_color := under_test.COLOR_RED
	snapshots: [3][]u8

	// When each placement draws
	placements := []under_test.Outline_Placement{.Inside, .Center, .Outside}
	for placement, index in placements {
		under_test.shapes_draw_rectangle_outline(rect, 4, inside_color, placement)
		snapshots[index] = _draw_options_snapshot()
		under_test.draw_flush()
	}
	defer for snapshot in snapshots {
		delete(snapshot)
	}

	// Then all three placements reach the backend with different vertices
	_expect_different_vertices(t, snapshots[0], snapshots[1], "rectangle inside and center")
	_expect_different_vertices(t, snapshots[1], snapshots[2], "rectangle center and outside")
}

@(test)
shapes_draw_rectangle_outline_defaults_to_inside :: proc(t: ^testing.T) {
	// Given a fake renderer and a rectangle
	_setup_draw_options_fake()
	defer _free_draw_options_fake()
	defer under_test.draw_flush()
	rect := under_test.Rect{10, 20, 80, 40}

	// When the old call and an explicit inside call draw
	under_test.shapes_draw_rectangle_outline(rect, 4, under_test.COLOR_RED)
	old := _draw_options_snapshot()
	defer delete(old)
	under_test.draw_flush()
	under_test.shapes_draw_rectangle_outline(rect, 4, under_test.COLOR_RED, .Inside)
	explicit := _draw_options_snapshot()
	defer delete(explicit)

	// Then both queue the same vertices
	_expect_same_vertices(t, old, explicit)
}

@(test)
shapes_draw_rectangle_outline_with_options_matches_the_rect_form :: proc(t: ^testing.T) {
	// Given a fake renderer and a rectangle with a placement and transform
	_setup_draw_options_fake()
	defer _free_draw_options_fake()
	defer under_test.draw_flush()
	rect := under_test.Rect{10, 20, 80, 40}
	origin := under_test.Vec2{5, 5}
	rotation := f32(0.25)

	// When the direct call draws
	under_test.shapes_draw_rectangle_outline(
		rect,
		4,
		under_test.COLOR_RED,
		.Outside,
		origin,
		rotation,
	)
	direct := _draw_options_snapshot()
	defer delete(direct)
	under_test.draw_flush()

	// And the options call draws
	under_test.shapes_draw_rectangle_outline_with_options(
		rect,
		4,
		under_test.COLOR_RED,
		{placement = .Outside, origin = origin, rotation = rotation},
	)
	options := _draw_options_snapshot()
	defer delete(options)

	// Then both queue the same vertices
	_expect_same_vertices(t, direct, options)
}

@(test)
shapes_draw_rectangle_outline_with_options_defaults_to_inside :: proc(t: ^testing.T) {
	// Given a fake renderer and options with no placement
	_setup_draw_options_fake()
	defer _free_draw_options_fake()
	defer under_test.draw_flush()
	rect := under_test.Rect{10, 20, 80, 40}

	// When unset options and an explicit inside placement draw
	under_test.shapes_draw_rectangle_outline_with_options(rect, 4, under_test.COLOR_RED, {})
	unset := _draw_options_snapshot()
	defer delete(unset)
	under_test.draw_flush()
	under_test.shapes_draw_rectangle_outline_with_options(
		rect,
		4,
		under_test.COLOR_RED,
		{placement = .Inside},
	)
	explicit := _draw_options_snapshot()
	defer delete(explicit)

	// Then both queue the same vertices
	_expect_same_vertices(t, unset, explicit)
}

@(test)
shapes_draw_rectangle_outline_vec_matches_the_rect_form :: proc(t: ^testing.T) {
	// Given a fake renderer and the same rectangle in both forms
	_setup_draw_options_fake()
	defer _free_draw_options_fake()
	defer under_test.draw_flush()
	rect := under_test.Rect{10, 20, 80, 40}

	// When the rect form draws
	under_test.shapes_draw_rectangle_outline(rect, 4, under_test.COLOR_RED, .Outside)
	rect_vertices := _draw_options_snapshot()
	defer delete(rect_vertices)
	under_test.draw_flush()

	// And the position and size form draws
	under_test.shapes_draw_rectangle_outline_vec(
		{10, 20},
		{80, 40},
		4,
		under_test.COLOR_RED,
		.Outside,
	)
	vec_vertices := _draw_options_snapshot()
	defer delete(vec_vertices)

	// Then both queue the same vertices
	_expect_same_vertices(t, rect_vertices, vec_vertices)
}

@(test)
shapes_draw_circle_outline_reaches_all_placements :: proc(t: ^testing.T) {
	// Given a fake renderer and a ring for each placement
	_setup_draw_options_fake()
	defer _free_draw_options_fake()
	defer under_test.draw_flush()
	center := under_test.Vec2{50, 50}
	snapshots: [3][]u8

	// When each placement draws
	placements := []under_test.Outline_Placement{.Inside, .Center, .Outside}
	for placement, index in placements {
		under_test.shapes_draw_circle_outline(center, 20, 4, under_test.COLOR_RED, 16, placement)
		snapshots[index] = _draw_options_snapshot()
		under_test.draw_flush()
	}
	defer for snapshot in snapshots {
		delete(snapshot)
	}

	// Then all three placements reach the backend with different vertices
	_expect_different_vertices(t, snapshots[0], snapshots[1], "circle inside and center")
	_expect_different_vertices(t, snapshots[1], snapshots[2], "circle center and outside")
}

@(test)
shapes_draw_circle_outline_defaults_to_center :: proc(t: ^testing.T) {
	// Given a fake renderer and a ring
	_setup_draw_options_fake()
	defer _free_draw_options_fake()
	defer under_test.draw_flush()
	center := under_test.Vec2{50, 50}

	// When the old call and an explicit center call draw
	under_test.shapes_draw_circle_outline(center, 20, 4, under_test.COLOR_RED)
	old := _draw_options_snapshot()
	defer delete(old)
	under_test.draw_flush()
	under_test.shapes_draw_circle_outline_with_options(
		center,
		20,
		4,
		under_test.COLOR_RED,
		{placement = .Center},
	)
	explicit := _draw_options_snapshot()
	defer delete(explicit)

	// Then both queue the same vertices
	_expect_same_vertices(t, old, explicit)
}
