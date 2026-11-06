package engine

import "core:math"

// Ray starts at origin and travels along direction up to max_distance pixels.
// The direction length does not matter.
Ray :: struct {
	origin:       Vec2,
	direction:    Vec2,
	max_distance: f32,
}

// Ray_Hit is a ray hit. distance is in pixels and normal points out of the hit
// shape.
Ray_Hit :: struct {
	hit:      bool,
	distance: f32,
	point:    Vec2,
	normal:   Vec2,
}

// ray_rect returns the first hit where ray enters rect.
ray_rect :: proc(ray: Ray, rect: Rect) -> (hit: Ray_Hit) {
	direction_length := math.sqrt_f32(_collision_distance_squared(ray.direction))
	if direction_length <= 1e-6 || ray.max_distance < 0 {
		return
	}
	direction := ray.direction / direction_length
	t_min: f32 = 0
	t_max := ray.max_distance
	normal: Vec2

	if abs(direction.x) <= 1e-6 {
		if ray.origin.x < rect.x || ray.origin.x > rect.x + rect.w {
			return
		}
	} else {
		inverse_x := 1 / direction.x
		t1 := (rect.x - ray.origin.x) * inverse_x
		t2 := (rect.x + rect.w - ray.origin.x) * inverse_x
		enter_normal := Vec2{-1, 0}
		if t1 > t2 {
			t1, t2 = t2, t1
			enter_normal = {1, 0}
		}
		if t1 > t_min {
			t_min = t1
			normal = enter_normal
		}
		t_max = min(t_max, t2)
	}

	if abs(direction.y) <= 1e-6 {
		if ray.origin.y < rect.y || ray.origin.y > rect.y + rect.h {
			return
		}
	} else {
		inverse_y := 1 / direction.y
		t1 := (rect.y - ray.origin.y) * inverse_y
		t2 := (rect.y + rect.h - ray.origin.y) * inverse_y
		enter_normal := Vec2{0, -1}
		if t1 > t2 {
			t1, t2 = t2, t1
			enter_normal = {0, 1}
		}
		if t1 > t_min {
			t_min = t1
			normal = enter_normal
		}
		t_max = min(t_max, t2)
	}

	if t_min > t_max || t_max < 0 {
		return
	}
	if t_min == 0 {
		normal = -direction
	}
	return Ray_Hit {
		hit = true,
		distance = t_min,
		point = ray.origin + direction * t_min,
		normal = normal,
	}
}

// ray_circle returns the nearest hit on the circle surface. It returns false
// when the ray misses or the circle has no radius.
ray_circle :: proc(ray: Ray, circle: Circle) -> (hit: Ray_Hit) {
	direction_length := math.sqrt_f32(_collision_distance_squared(ray.direction))
	if direction_length <= 1e-6 || ray.max_distance < 0 || circle.radius <= 0 {
		return
	}
	direction := ray.direction / direction_length
	offset := ray.origin - circle.center
	b := _collision_dot(offset, direction)
	c := _collision_distance_squared(offset) - circle.radius * circle.radius
	discriminant := b * b - c
	if discriminant < 0 {
		return
	}
	root := math.sqrt_f32(discriminant)
	distance := -b - root
	if distance < 0 {
		distance = -b + root
	}
	if distance < 0 || distance > ray.max_distance {
		return
	}
	point := ray.origin + direction * distance
	return Ray_Hit {
		hit = true,
		distance = distance,
		point = point,
		normal = (point - circle.center) / circle.radius,
	}
}

// ray_segment returns the hit on the segment line. The normal faces the ray.
ray_segment :: proc(ray: Ray, segment: Line) -> (hit: Ray_Hit) {
	direction_length := math.sqrt_f32(_collision_distance_squared(ray.direction))
	if direction_length <= 1e-6 || ray.max_distance < 0 {
		return
	}
	direction := ray.direction / direction_length
	ray_line := Line {
		start = ray.origin,
		end   = ray.origin + direction * ray.max_distance,
	}
	intersection, found := collision_line_line(ray_line, segment)
	if !found {
		return
	}
	distance := intersection.t * ray.max_distance
	segment_direction := segment.end - segment.start
	segment_length := math.sqrt_f32(_collision_distance_squared(segment_direction))
	if segment_length <= 1e-6 {
		return
	}
	normal := Vec2{-segment_direction.y, segment_direction.x} / segment_length
	if _collision_dot(normal, direction) > 0 {
		normal = -normal
	}
	return Ray_Hit{hit = true, distance = distance, point = intersection.point, normal = normal}
}

// ray_world_map walks tiles until is_solid returns true. It returns the hit, the
// solid tile, and found. The walk stops after 4096 steps.
ray_world_map :: proc(
	world_map: ^World_Map($Tile),
	ray: Ray,
	is_solid: proc(world_map: ^World_Map(Tile), position: Tile_Position) -> bool,
) -> (
	hit: Ray_Hit,
	tile_position: Tile_Position,
	found: bool,
) {
	direction_length := math.sqrt_f32(_collision_distance_squared(ray.direction))
	if direction_length <= 1e-6 || ray.max_distance < 0 {
		return {}, {}, false
	}
	direction := ray.direction / direction_length
	tile_size := f32(world_map.tile_size)
	current_tile := Tile_Position {
		int(math.floor(ray.origin.x / tile_size)),
		int(math.floor(ray.origin.y / tile_size)),
	}

	step_x, step_y: int
	t_max_x: f32 = 1e30
	t_max_y: f32 = 1e30
	t_delta_x: f32 = 1e30
	t_delta_y: f32 = 1e30
	if direction.x > 0 {
		step_x = 1
		t_delta_x = tile_size / direction.x
		t_max_x = (f32(current_tile.x + 1) * tile_size - ray.origin.x) / direction.x
	} else if direction.x < 0 {
		step_x = -1
		t_delta_x = -tile_size / direction.x
		t_max_x = (f32(current_tile.x) * tile_size - ray.origin.x) / direction.x
	}
	if direction.y > 0 {
		step_y = 1
		t_delta_y = tile_size / direction.y
		t_max_y = (f32(current_tile.y + 1) * tile_size - ray.origin.y) / direction.y
	} else if direction.y < 0 {
		step_y = -1
		t_delta_y = -tile_size / direction.y
		t_max_y = (f32(current_tile.y) * tile_size - ray.origin.y) / direction.y
	}

	t_entry: f32 = 0
	normal: Vec2
	for _ in 0 ..< 4096 {
		if is_solid(world_map, current_tile) {
			hit_normal := normal
			if t_entry == 0 {
				hit_normal = -direction
			}
			return Ray_Hit {
					hit = true,
					distance = t_entry,
					point = ray.origin + direction * t_entry,
					normal = hit_normal,
				},
				current_tile,
				true
		}

		if t_max_x < t_max_y {
			t_entry = t_max_x
			if t_entry > ray.max_distance {
				break
			}
			current_tile.x += step_x
			t_max_x += t_delta_x
			normal = {-f32(step_x), 0}
		} else {
			t_entry = t_max_y
			if t_entry > ray.max_distance {
				break
			}
			current_tile.y += step_y
			t_max_y += t_delta_y
			normal = {0, -f32(step_y)}
		}
	}
	return {}, {}, false
}
