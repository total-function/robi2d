package assetlib

import "core:math"
import "core:slice"
import "core:testing"

@(private)
_raster_test_color :: proc(t: ^testing.T, image: ^RGBA_Image, x, y: int) -> RGBA_Pixel {
	color, ok := png_write_image_get(image, x, y)
	if !testing.expectf(t, ok, "pixel %d,%d is out of bounds", x, y) {
		return {}
	}
	return color
}

@(test)
raster_render_fills_a_single_pixel :: proc(t: ^testing.T) {
	// Given a shape that covers a one pixel image exactly
	points := [4]Vec2{{0, 0}, {1, 0}, {1, 1}, {0, 1}}
	polygons := []Polyline{{points = points[:], closed = true}}
	shapes := []Raster_Shape {
		{
			polygons = polygons,
			fill = Raster_Fill{kind = .Solid, color = RGBA_Pixel{10, 20, 30, 255}},
			winding = .Non_Zero,
			opacity = 255,
		},
	}

	// When the shape is rendered
	image, err := raster_render(shapes, 1, 1)
	if !testing.expect_value(t, err, Raster_Error.None) {
		return
	}
	defer png_write_image_destroy(&image)

	// Then the pixel is the solid color at full alpha
	testing.expect_value(t, _raster_test_color(t, &image, 0, 0), RGBA_Pixel{10, 20, 30, 255})
}

@(test)
raster_render_covers_half_a_pixel :: proc(t: ^testing.T) {
	// Given a rectangle that covers half of one pixel
	points := [4]Vec2{{0, 0}, {0.5, 0}, {0.5, 1}, {0, 1}}
	polygons := []Polyline{{points = points[:]}}
	shapes := []Raster_Shape {
		{
			polygons = polygons,
			fill = Raster_Fill{kind = .Solid, color = RGBA_Pixel{255, 0, 0, 255}},
			opacity = 255,
		},
	}

	// When the shape is rendered
	image, err := raster_render(shapes, 1, 1)
	if !testing.expect_value(t, err, Raster_Error.None) {
		return
	}
	defer png_write_image_destroy(&image)

	// Then half coverage becomes about half alpha
	color := _raster_test_color(t, &image, 0, 0)
	testing.expectf(t, color[3] == 128, "alpha is %d, want 128", color[3])
	testing.expect_value(t, color[0], u8(255))
}

@(test)
raster_render_fills_half_of_a_pixel_for_a_triangle :: proc(t: ^testing.T) {
	// Given a triangle that covers half of one pixel
	points := [3]Vec2{{0, 0}, {1, 0}, {0, 1}}
	polygons := []Polyline{{points = points[:]}}
	shapes := []Raster_Shape {
		{
			polygons = polygons,
			fill = Raster_Fill{kind = .Solid, color = RGBA_Pixel{0, 255, 0, 255}},
			opacity = 255,
		},
	}

	// When the shape is rendered
	image, err := raster_render(shapes, 1, 1)
	if !testing.expect_value(t, err, Raster_Error.None) {
		return
	}
	defer png_write_image_destroy(&image)

	// Then the triangle covers half the pixel
	color := _raster_test_color(t, &image, 0, 0)
	testing.expectf(t, color[3] == 128, "alpha is %d, want 128", color[3])
}

@(test)
raster_render_even_odd_keeps_a_hole :: proc(t: ^testing.T) {
	// Given an outer square and an inner square
	outer_points := [4]Vec2{{0, 0}, {4, 0}, {4, 4}, {0, 4}}
	inner_points := [4]Vec2{{1, 1}, {3, 1}, {3, 3}, {1, 3}}
	polygons := []Polyline{{points = outer_points[:]}, {points = inner_points[:]}}
	shapes := []Raster_Shape {
		{
			polygons = polygons,
			fill = Raster_Fill{kind = .Solid, color = RGBA_Pixel{255, 255, 255, 255}},
			winding = .Even_Odd,
			opacity = 255,
		},
	}

	// When the shape is rendered with the even-odd rule
	image, err := raster_render(shapes, 4, 4)
	if !testing.expect_value(t, err, Raster_Error.None) {
		return
	}
	defer png_write_image_destroy(&image)

	// Then the inner square is empty and the ring is filled
	testing.expect_value(t, _raster_test_color(t, &image, 0, 0)[3], u8(255))
	testing.expect_value(t, _raster_test_color(t, &image, 1, 1)[3], u8(0))
	testing.expect_value(t, _raster_test_color(t, &image, 2, 2)[3], u8(0))
}

@(test)
raster_render_non_zero_unions_overlapping_shapes :: proc(t: ^testing.T) {
	// Given an outer square and an inner square with the same orientation
	outer_points := [4]Vec2{{0, 0}, {4, 0}, {4, 4}, {0, 4}}
	inner_points := [4]Vec2{{1, 1}, {3, 1}, {3, 3}, {1, 3}}
	polygons := []Polyline{{points = outer_points[:]}, {points = inner_points[:]}}

	// When the shape is rendered with the nonzero rule
	shapes := []Raster_Shape {
		{
			polygons = polygons,
			fill = Raster_Fill{kind = .Solid, color = RGBA_Pixel{255, 0, 0, 255}},
			winding = .Non_Zero,
			opacity = 255,
		},
	}
	image, err := raster_render(shapes, 4, 4)
	if !testing.expect_value(t, err, Raster_Error.None) {
		return
	}
	defer png_write_image_destroy(&image)

	// Then the overlap stays filled
	testing.expect_value(t, _raster_test_color(t, &image, 2, 2)[3], u8(255))
}

@(test)
raster_render_non_zero_honors_reversed_winding :: proc(t: ^testing.T) {
	// Given an inner square wound the opposite way
	outer_points := [4]Vec2{{0, 0}, {4, 0}, {4, 4}, {0, 4}}
	inner_points := [4]Vec2{{1, 1}, {1, 3}, {3, 3}, {3, 1}}
	polygons := []Polyline{{points = outer_points[:]}, {points = inner_points[:]}}
	shapes := []Raster_Shape {
		{
			polygons = polygons,
			fill = Raster_Fill{kind = .Solid, color = RGBA_Pixel{0, 0, 255, 255}},
			winding = .Non_Zero,
			opacity = 255,
		},
	}

	// When the shape is rendered
	image, err := raster_render(shapes, 4, 4)
	if !testing.expect_value(t, err, Raster_Error.None) {
		return
	}
	defer png_write_image_destroy(&image)

	// Then the opposite winding cancels and leaves a hole
	testing.expect_value(t, _raster_test_color(t, &image, 2, 2)[3], u8(0))
	testing.expect_value(t, _raster_test_color(t, &image, 0, 0)[3], u8(255))
}

@(test)
raster_render_linear_gradient_uses_pixel_centers :: proc(t: ^testing.T) {
	// Given a full image with a black-to-white horizontal gradient
	points := [4]Vec2{{0, 0}, {4, 0}, {4, 1}, {0, 1}}
	polygons := []Polyline{{points = points[:]}}
	shapes := []Raster_Shape {
		{
			polygons = polygons,
			fill = Raster_Fill {
				kind = .Linear,
				color = RGBA_Pixel{0, 0, 0, 255},
				color2 = RGBA_Pixel{255, 255, 255, 255},
				from = Vec2{0, 0},
				to = Vec2{4, 0},
			},
			opacity = 255,
		},
	}

	// When the shape is rendered
	image, err := raster_render(shapes, 4, 1)
	if !testing.expect_value(t, err, Raster_Error.None) {
		return
	}
	defer png_write_image_destroy(&image)

	// Then each pixel takes the gradient value at its center
	left := _raster_test_color(t, &image, 0, 0)
	right := _raster_test_color(t, &image, 3, 0)
	testing.expectf(t, left[0] >= 30 && left[0] <= 34, "left red is %d", left[0])
	testing.expectf(t, right[0] >= 221 && right[0] <= 225, "right red is %d", right[0])
}

@(test)
raster_render_radial_gradient_uses_radius :: proc(t: ^testing.T) {
	// Given a full image with a red-to-blue radial gradient
	points := [4]Vec2{{0, 0}, {5, 0}, {5, 5}, {0, 5}}
	polygons := []Polyline{{points = points[:]}}
	shapes := []Raster_Shape {
		{
			polygons = polygons,
			fill = Raster_Fill {
				kind = .Radial,
				color = RGBA_Pixel{255, 0, 0, 255},
				color2 = RGBA_Pixel{0, 0, 255, 255},
				from = Vec2{2.5, 2.5},
				radius = 2,
			},
			opacity = 255,
		},
	}

	// When the shape is rendered
	image, err := raster_render(shapes, 5, 5)
	if !testing.expect_value(t, err, Raster_Error.None) {
		return
	}
	defer png_write_image_destroy(&image)

	// Then the center is the first color and the edge is the second color
	center := _raster_test_color(t, &image, 2, 2)
	edge := _raster_test_color(t, &image, 4, 2)
	testing.expect_value(t, center, RGBA_Pixel{255, 0, 0, 255})
	testing.expect_value(t, edge, RGBA_Pixel{0, 0, 255, 255})
}

@(test)
raster_render_blends_shapes_in_order :: proc(t: ^testing.T) {
	// Given a red shape and a half transparent blue shape over it
	points := [4]Vec2{{0, 0}, {2, 0}, {2, 2}, {0, 2}}
	polygons := []Polyline{{points = points[:]}}
	shapes := []Raster_Shape {
		{
			polygons = polygons,
			fill = Raster_Fill{kind = .Solid, color = RGBA_Pixel{255, 0, 0, 255}},
			opacity = 255,
		},
		{
			polygons = polygons,
			fill = Raster_Fill{kind = .Solid, color = RGBA_Pixel{0, 0, 255, 128}},
			opacity = 255,
		},
	}

	// When both are rendered
	image, err := raster_render(shapes, 2, 2)
	if !testing.expect_value(t, err, Raster_Error.None) {
		return
	}
	defer png_write_image_destroy(&image)

	// Then source-over blending mixes both colors
	color := _raster_test_color(t, &image, 0, 0)
	testing.expectf(t, color[0] == 127, "red is %d, want 127", color[0])
	testing.expectf(t, color[2] == 128, "blue is %d, want 128", color[2])
	testing.expect_value(t, color[3], u8(255))
}

@(test)
raster_render_applies_shape_opacity :: proc(t: ^testing.T) {
	// Given a fully covering opaque red shape with half opacity
	points := [4]Vec2{{0, 0}, {1, 0}, {1, 1}, {0, 1}}
	polygons := []Polyline{{points = points[:]}}
	shapes := []Raster_Shape {
		{
			polygons = polygons,
			fill = Raster_Fill{kind = .Solid, color = RGBA_Pixel{255, 0, 0, 255}},
			opacity = 128,
		},
	}

	// When it is rendered
	image, err := raster_render(shapes, 1, 1)
	if !testing.expect_value(t, err, Raster_Error.None) {
		return
	}
	defer png_write_image_destroy(&image)

	// Then the alpha is half
	color := _raster_test_color(t, &image, 0, 0)
	testing.expect_value(t, color[3], u8(128))
	testing.expect_value(t, color[0], u8(255))
}

@(test)
raster_render_clips_to_image_bounds :: proc(t: ^testing.T) {
	// Given a shape that hangs off the top-left corner
	points := [4]Vec2{{-5, -5}, {1, -5}, {1, 1}, {-5, 1}}
	polygons := []Polyline{{points = points[:]}}
	shapes := []Raster_Shape {
		{
			polygons = polygons,
			fill = Raster_Fill{kind = .Solid, color = RGBA_Pixel{255, 255, 0, 255}},
			opacity = 255,
		},
	}

	// When it is rendered into a small image
	image, err := raster_render(shapes, 2, 2)
	if !testing.expect_value(t, err, Raster_Error.None) {
		return
	}
	defer png_write_image_destroy(&image)

	// Then only the covered pixel is painted
	testing.expect_value(t, _raster_test_color(t, &image, 0, 0)[3], u8(255))
	testing.expect_value(t, _raster_test_color(t, &image, 1, 1)[3], u8(0))

	// When a shape lies entirely outside
	far_points := [4]Vec2{{10, 10}, {20, 10}, {20, 20}, {10, 20}}
	far_polygons := []Polyline{{points = far_points[:]}}
	far_shapes := []Raster_Shape {
		{
			polygons = far_polygons,
			fill = Raster_Fill{kind = .Solid, color = RGBA_Pixel{255, 0, 0, 255}},
			opacity = 255,
		},
	}
	far_image, far_err := raster_render(far_shapes, 2, 2)

	// Then nothing is painted
	testing.expect_value(t, far_err, Raster_Error.None)
	defer png_write_image_destroy(&far_image)
	for y in 0 ..< 2 {
		for x in 0 ..< 2 {
			testing.expect_value(t, _raster_test_color(t, &far_image, x, y)[3], u8(0))
		}
	}
}

@(test)
raster_render_skips_empty_and_transparent_shapes :: proc(t: ^testing.T) {
	// Given an empty shape list
	image, err := raster_render(nil, 2, 2)
	if !testing.expect_value(t, err, Raster_Error.None) {
		return
	}

	// Then the image is fully transparent
	for y in 0 ..< 2 {
		for x in 0 ..< 2 {
			testing.expect_value(t, _raster_test_color(t, &image, x, y)[3], u8(0))
		}
	}
	png_write_image_destroy(&image)

	// Given shapes with no polygons, zero fill alpha, and zero opacity
	points := [4]Vec2{{0, 0}, {2, 0}, {2, 2}, {0, 2}}
	polygons := []Polyline{{points = points[:]}}
	empty_shapes := []Raster_Shape{{fill = Raster_Fill{kind = .Solid, color = {255, 0, 0, 255}}}}
	transparent_shapes := []Raster_Shape {
		{
			polygons = polygons,
			fill = Raster_Fill{kind = .Solid, color = {255, 0, 0, 0}},
			opacity = 255,
		},
		{
			polygons = polygons,
			fill = Raster_Fill{kind = .Solid, color = {255, 0, 0, 255}},
			opacity = 0,
		},
	}
	empty_image, empty_err := raster_render(empty_shapes, 2, 2)
	testing.expect_value(t, empty_err, Raster_Error.None)
	defer png_write_image_destroy(&empty_image)
	transparent_image, transparent_err := raster_render(transparent_shapes, 2, 2)
	testing.expect_value(t, transparent_err, Raster_Error.None)
	defer png_write_image_destroy(&transparent_image)

	// Then every pixel stays transparent
	testing.expect_value(t, _raster_test_color(t, &empty_image, 0, 0)[3], u8(0))
	testing.expect_value(t, _raster_test_color(t, &transparent_image, 0, 0)[3], u8(0))
}

@(test)
raster_render_rejects_bad_dimensions_and_options :: proc(t: ^testing.T) {
	// Given no shapes
	// When the dimensions are not positive
	_, width_err := raster_render(nil, 0, 4)
	_, height_err := raster_render(nil, 4, 0)

	// Then the dimensions are rejected
	testing.expect_value(t, width_err, Raster_Error.Invalid_Dimensions)
	testing.expect_value(t, height_err, Raster_Error.Invalid_Dimensions)

	// When the sample count is outside the valid range
	_, low_err := raster_render(nil, 4, 4, Raster_Options{vertical_samples = -1})
	_, high_err := raster_render(
		nil,
		4,
		4,
		Raster_Options{vertical_samples = RASTER_MAX_VERTICAL_SAMPLES + 1},
	)

	// Then the options are rejected
	testing.expect_value(t, low_err, Raster_Error.Invalid_Options)
	testing.expect_value(t, high_err, Raster_Error.Invalid_Options)
}

@(test)
raster_render_is_deterministic :: proc(t: ^testing.T) {
	// Given a circle path flattened to polygons
	path, path_err := path_circle(Vec2{64, 64}, 50)
	if !testing.expect_value(t, path_err, Path_Error.None) {
		return
	}
	defer path_destroy(&path)
	polygons, flatten_err := path_flatten(path, 0.2)
	if !testing.expect_value(t, flatten_err, Path_Error.None) {
		return
	}
	defer path_polylines_destroy(polygons)
	shapes := []Raster_Shape {
		{
			polygons = polygons,
			fill = Raster_Fill {
				kind = .Linear,
				color = RGBA_Pixel{255, 0, 0, 255},
				color2 = RGBA_Pixel{0, 0, 255, 255},
				from = Vec2{14, 64},
				to = Vec2{114, 64},
			},
			opacity = 200,
		},
	}

	// When the same shapes are rendered twice
	first, first_err := raster_render(shapes, 128, 128)
	if !testing.expect_value(t, first_err, Raster_Error.None) {
		return
	}
	defer png_write_image_destroy(&first)
	second, second_err := raster_render(shapes, 128, 128)
	if !testing.expect_value(t, second_err, Raster_Error.None) {
		return
	}
	defer png_write_image_destroy(&second)

	// Then the pixels and PNG bytes are identical
	testing.expect(t, slice.equal(first.pixels, second.pixels), "pixels differ")
	first_png, first_png_err := png_write_encode(first)
	if !testing.expect_value(t, first_png_err, Png_Write_Error.None) {
		return
	}
	defer delete(first_png)
	second_png, second_png_err := png_write_encode(second)
	if !testing.expect_value(t, second_png_err, Png_Write_Error.None) {
		return
	}
	defer delete(second_png)
	testing.expect(t, slice.equal(first_png, second_png), "PNG bytes differ")
}

@(test)
raster_render_circle_smoke_fills_expected_pixels :: proc(t: ^testing.T) {
	// Given a large circle
	path, path_err := path_circle(Vec2{128, 128}, 100)
	if !testing.expect_value(t, path_err, Path_Error.None) {
		return
	}
	defer path_destroy(&path)
	polygons, flatten_err := path_flatten(path, 0.2)
	if !testing.expect_value(t, flatten_err, Path_Error.None) {
		return
	}
	defer path_polylines_destroy(polygons)
	shapes := []Raster_Shape {
		{
			polygons = polygons,
			fill = Raster_Fill{kind = .Solid, color = RGBA_Pixel{255, 255, 255, 255}},
			opacity = 255,
		},
	}

	// When it is rendered into a 256 by 256 image
	image, err := raster_render(shapes, 256, 256)
	if !testing.expect_value(t, err, Raster_Error.None) {
		return
	}
	defer png_write_image_destroy(&image)

	// Then the center is filled, the edge is anti-aliased, and the corner is
	// empty
	testing.expect_value(t, _raster_test_color(t, &image, 128, 128)[3], u8(255))
	edge := _raster_test_color(t, &image, 28, 128)[3]
	testing.expectf(t, edge > 0 && edge < 255, "edge alpha is %d, want a partial value", edge)
	testing.expect_value(t, _raster_test_color(t, &image, 0, 0)[3], u8(0))
}

@(test)
raster_render_linear_gradient_clamps_to_end_colors :: proc(t: ^testing.T) {
	// Given a horizontal gradient that spans only the middle two pixels
	points := [4]Vec2{{0, 0}, {4, 0}, {4, 1}, {0, 1}}
	polygons := []Polyline{{points = points[:]}}
	shapes := []Raster_Shape {
		{
			polygons = polygons,
			fill = Raster_Fill {
				kind = .Linear,
				color = RGBA_Pixel{0, 0, 0, 255},
				color2 = RGBA_Pixel{255, 255, 255, 255},
				from = Vec2{1, 0},
				to = Vec2{2, 0},
			},
			opacity = 255,
		},
	}

	// When it is rendered
	image, err := raster_render(shapes, 4, 1)
	if !testing.expect_value(t, err, Raster_Error.None) {
		return
	}
	defer png_write_image_destroy(&image)

	// Then values before from and after to take the end colors
	testing.expect_value(t, _raster_test_color(t, &image, 0, 0), RGBA_Pixel{0, 0, 0, 255})
	testing.expect_value(t, _raster_test_color(t, &image, 3, 0), RGBA_Pixel{255, 255, 255, 255})
	testing.expect_value(t, _raster_test_color(t, &image, 1, 0), RGBA_Pixel{128, 128, 128, 255})
}

@(test)
raster_render_radial_gradient_clamps_to_end_colors :: proc(t: ^testing.T) {
	// Given a radial gradient with a one unit radius in the image center
	points := [4]Vec2{{0, 0}, {5, 0}, {5, 5}, {0, 5}}
	polygons := []Polyline{{points = points[:]}}
	shapes := []Raster_Shape {
		{
			polygons = polygons,
			fill = Raster_Fill {
				kind = .Radial,
				color = RGBA_Pixel{255, 0, 0, 255},
				color2 = RGBA_Pixel{0, 0, 255, 255},
				from = Vec2{2.5, 2.5},
				radius = 1,
			},
			opacity = 255,
		},
	}

	// When it is rendered
	image, err := raster_render(shapes, 5, 5)
	if !testing.expect_value(t, err, Raster_Error.None) {
		return
	}
	defer png_write_image_destroy(&image)

	// Then distances beyond the radius take the second color
	testing.expect_value(t, _raster_test_color(t, &image, 2, 2), RGBA_Pixel{255, 0, 0, 255})
	testing.expect_value(t, _raster_test_color(t, &image, 4, 2), RGBA_Pixel{0, 0, 255, 255})
}

@(test)
raster_render_degenerate_gradients_use_the_first_color :: proc(t: ^testing.T) {
	// Given a linear fill with equal endpoints and a radial fill with radius
	// zero
	points := [4]Vec2{{0, 0}, {1, 0}, {1, 1}, {0, 1}}
	polygons := []Polyline{{points = points[:]}}
	linear_shapes := []Raster_Shape {
		{
			polygons = polygons,
			fill = Raster_Fill {
				kind = .Linear,
				color = RGBA_Pixel{10, 20, 30, 255},
				color2 = RGBA_Pixel{200, 210, 220, 255},
				from = Vec2{0, 0},
				to = Vec2{0, 0},
			},
			opacity = 255,
		},
	}
	radial_shapes := []Raster_Shape {
		{
			polygons = polygons,
			fill = Raster_Fill {
				kind = .Radial,
				color = RGBA_Pixel{40, 50, 60, 255},
				color2 = RGBA_Pixel{200, 210, 220, 255},
				from = Vec2{0, 0},
				radius = 0,
			},
			opacity = 255,
		},
	}

	// When each is rendered
	linear_image, linear_err := raster_render(linear_shapes, 1, 1)
	if !testing.expect_value(t, linear_err, Raster_Error.None) {
		return
	}
	defer png_write_image_destroy(&linear_image)
	radial_image, radial_err := raster_render(radial_shapes, 1, 1)
	if !testing.expect_value(t, radial_err, Raster_Error.None) {
		return
	}
	defer png_write_image_destroy(&radial_image)

	// Then both use their first color
	testing.expect_value(
		t,
		_raster_test_color(t, &linear_image, 0, 0),
		RGBA_Pixel{10, 20, 30, 255},
	)
	testing.expect_value(
		t,
		_raster_test_color(t, &radial_image, 0, 0),
		RGBA_Pixel{40, 50, 60, 255},
	)
}

@(test)
raster_render_validates_shapes_before_skipping_them :: proc(t: ^testing.T) {
	// Given a polygon with a non-finite point
	bad_points := [3]Vec2{{0, 0}, {1, 0}, {math.INF_F64, 1}}
	bad_polygons := []Polyline{{points = bad_points[:]}}
	shape := Raster_Shape {
		polygons = bad_polygons,
		fill = Raster_Fill{kind = .Solid, color = {255, 255, 255, 255}},
		opacity = 255,
	}

	// When it is rendered, and again with zero opacity
	_, shape_err := raster_render([]Raster_Shape{shape}, 2, 2)
	shape.opacity = 0
	_, hidden_shape_err := raster_render([]Raster_Shape{shape}, 2, 2)

	// Then the bad point is reported both times
	testing.expect_value(t, shape_err, Raster_Error.Invalid_Shape)
	testing.expect_value(t, hidden_shape_err, Raster_Error.Invalid_Shape)

	// Given a gradient fill with a non-finite start point and no polygons
	bad_fill_shape := Raster_Shape {
		fill = Raster_Fill{kind = .Linear, from = Vec2{math.QNAN_F64, 0}, to = Vec2{1, 0}},
		opacity = 255,
	}

	// When it is rendered, and again with zero opacity
	_, fill_err := raster_render([]Raster_Shape{bad_fill_shape}, 2, 2)
	bad_fill_shape.opacity = 0
	_, hidden_fill_err := raster_render([]Raster_Shape{bad_fill_shape}, 2, 2)

	// Then the bad fill is reported both times
	testing.expect_value(t, fill_err, Raster_Error.Invalid_Fill)
	testing.expect_value(t, hidden_fill_err, Raster_Error.Invalid_Fill)
}

@(test)
raster_render_fills_a_bowtie_with_both_winding_rules :: proc(t: ^testing.T) {
	// Given a self-intersecting bowtie
	points := [4]Vec2{{0, 0}, {8, 0}, {0, 8}, {8, 8}}
	polygons := []Polyline{{points = points[:]}}
	shapes := []Raster_Shape {
		{
			polygons = polygons,
			fill = Raster_Fill{kind = .Solid, color = {255, 255, 255, 255}},
			winding = .Non_Zero,
			opacity = 255,
		},
	}

	// When it is rendered with each winding rule
	non_zero, non_zero_err := raster_render(shapes, 8, 8)
	if !testing.expect_value(t, non_zero_err, Raster_Error.None) {
		return
	}
	defer png_write_image_destroy(&non_zero)
	shapes[0].winding = .Even_Odd
	even_odd, even_odd_err := raster_render(shapes, 8, 8)
	if !testing.expect_value(t, even_odd_err, Raster_Error.None) {
		return
	}
	defer png_write_image_destroy(&even_odd)

	// Then both rules fill the lobes and leave the narrow waist empty
	for image in ([]^RGBA_Image{&non_zero, &even_odd}) {
		testing.expect_value(t, _raster_test_color(t, image, 4, 1)[3], u8(255))
		testing.expect_value(t, _raster_test_color(t, image, 4, 7)[3], u8(255))
		testing.expect_value(t, _raster_test_color(t, image, 0, 4)[3], u8(0))
		testing.expect_value(t, _raster_test_color(t, image, 7, 4)[3], u8(0))
	}
	testing.expect(t, slice.equal(non_zero.pixels, even_odd.pixels), "winding rules differ")
}
