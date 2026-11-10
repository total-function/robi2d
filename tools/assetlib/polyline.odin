package assetlib

// Polyline is one flattened subpath.
//
// points is owned by the caller. closed marks a subpath that was closed with
// the SVG Z command. A filled shape closes every polyline even when closed is
// false.
Polyline :: struct {
	points: []Vec2,
	closed: bool,
}

// polyline_bounds returns the bounding rectangle of a polyline.
//
// It returns the zero rectangle when the polyline has no points.
polyline_bounds :: proc(polyline: Polyline) -> Rect {
	if len(polyline.points) == 0 {
		return {}
	}
	minimum := polyline.points[0]
	maximum := polyline.points[0]
	for point in polyline.points[1:] {
		minimum.x = min(minimum.x, point.x)
		minimum.y = min(minimum.y, point.y)
		maximum.x = max(maximum.x, point.x)
		maximum.y = max(maximum.y, point.y)
	}
	return Rect{x = minimum.x, y = minimum.y, w = maximum.x - minimum.x, h = maximum.y - minimum.y}
}

// polyline_destroy frees the point buffer of a polyline.
//
// The caller must pass the allocator that created the points. The polyline is
// set to its zero value.
polyline_destroy :: proc(polyline: ^Polyline, allocator := context.allocator) {
	if polyline == nil {
		return
	}
	delete(polyline.points, allocator)
	polyline^ = {}
}
