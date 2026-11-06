package engine

import "base:runtime"
import "core:slice"

// Atlas_Pack_Entry is one requested atlas region size in texels.
Atlas_Pack_Entry :: struct {
	width:  int,
	height: int,
}

// Atlas_Pack_Placement is the packed position and size of one entry.
Atlas_Pack_Placement :: struct {
	x:      int,
	y:      int,
	width:  int,
	height: int,
}

// Atlas_Pack_Result owns the placements slice.
Atlas_Pack_Result :: struct {
	// placements holds one packed rectangle per input entry, in input order.
	placements: []Atlas_Pack_Placement,
	// width is the used atlas width in texels.
	width:      int,
	// height is the used atlas height in texels.
	height:     int,
	// allocator owns placements. atlas_pack_destroy frees it.
	allocator:  runtime.Allocator,
}

@(private = "file")
_Atlas_Pack_Order :: struct {
	index:  int,
	height: int,
}

@(private = "file")
_Atlas_Pack_Row :: struct {
	// y is the top edge of the row in texels.
	y:        int,
	// height is the tallest entry in the row in texels.
	height:   int,
	// cursor_x is the next free x position in the row.
	cursor_x: int,
}

@(private = "file")
_atlas_pack_order :: proc(left, right: _Atlas_Pack_Order) -> slice.Ordering {
	if left.height != right.height {
		return left.height > right.height ? .Less : .Greater
	}
	return slice.cmp(left.index, right.index)
}

// atlas_pack shelves entries into rows no wider than max_width.
// Output order matches input order. padding is the empty gap between entries,
// and a negative padding counts as zero.
// Returns ok = false when an entry is <= 0 or wider than max_width.
// The caller owns result and calls atlas_pack_destroy when done.
atlas_pack :: proc(
	entries: []Atlas_Pack_Entry,
	max_width: int,
	padding: int = 0,
	allocator: runtime.Allocator = context.allocator,
) -> (
	result: Atlas_Pack_Result,
	ok: bool,
) {
	pack_padding := max(padding, 0)
	result.allocator = allocator
	if len(entries) == 0 {
		return result, true
	}
	for entry in entries {
		if entry.width <= 0 || entry.height <= 0 {
			return Atlas_Pack_Result{}, false
		}
		if entry.width > max_width {
			return Atlas_Pack_Result{}, false
		}
	}

	placements := make([]Atlas_Pack_Placement, len(entries), allocator)
	if placements == nil {
		return Atlas_Pack_Result{}, false
	}
	order := make([]_Atlas_Pack_Order, len(entries), allocator)
	if order == nil {
		delete(placements, allocator)
		return Atlas_Pack_Result{}, false
	}
	defer delete(order, allocator)

	for entry, index in entries {
		order[index] = _Atlas_Pack_Order {
			index  = index,
			height = entry.height,
		}
	}
	slice.sort_by_cmp(order, _atlas_pack_order)

	rows := make([dynamic]_Atlas_Pack_Row, 0, len(entries), allocator)
	if rows == nil {
		delete(placements, allocator)
		return Atlas_Pack_Result{}, false
	}
	defer delete(rows)

	for item in order {
		entry := entries[item.index]
		placed := false
		for row_index in 0 ..< len(rows) {
			row := &rows[row_index]
			if entry.height > row.height || row.cursor_x + entry.width > max_width {
				continue
			}
			placements[item.index] = Atlas_Pack_Placement {
				x      = row.cursor_x,
				y      = row.y,
				width  = entry.width,
				height = entry.height,
			}
			row.cursor_x += entry.width + pack_padding
			placed = true
			break
		}
		if placed {
			continue
		}

		row_y := 0
		if len(rows) > 0 {
			last_row := rows[len(rows) - 1]
			row_y = last_row.y + last_row.height + pack_padding
		}
		append(
			&rows,
			_Atlas_Pack_Row {
				y = row_y,
				height = entry.height,
				cursor_x = entry.width + pack_padding,
			},
		)
		placements[item.index] = Atlas_Pack_Placement {
			x      = 0,
			y      = row_y,
			width  = entry.width,
			height = entry.height,
		}
	}

	result.placements = placements
	for placement in placements {
		if placement.x + placement.width > result.width {
			result.width = placement.x + placement.width
		}
		if placement.y + placement.height > result.height {
			result.height = placement.y + placement.height
		}
	}
	return result, true
}

// atlas_pack_destroy frees the placements and zeroes the result.
// A second call is safe.
atlas_pack_destroy :: proc(result: ^Atlas_Pack_Result) {
	if result == nil {
		return
	}
	if result.placements != nil {
		delete(result.placements, result.allocator)
	}
	result^ = {}
}
