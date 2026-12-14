module generator

// DungeonFeature digs a cobblestone room with a spawner and up to two chests
// into a cave wall. A spot is only taken when floor and ceiling are solid all
// over and the walls open onto a cave in one to five places.
//
// The spawner and chests go in as bare blocks: generated chunks carry no
// block entities, so the spawner has no mob set and the chests start empty.
pub struct DungeonFeature {
pub:
	min_y int = 8
	max_y int = 120
}

pub fn (f DungeonFeature) place(mut c Chunk, x int, z int, mut r Random) bool {
	rx := r.next_bounded_int(2) + 2
	rz := r.next_bounded_int(2) + 2
	cx := r.next_range(rx + 1, 14 - rx)
	cz := r.next_range(rz + 1, 14 - rz)
	y := r.next_range(f.min_y, f.max_y)
	if y - 1 <= c.min_y || y + 4 > c.top_y() {
		return false
	}
	if !dungeon_fits(c, cx, y, cz, rx, rz) {
		return false
	}
	build_dungeon(mut c, cx, y, cz, rx, rz, mut r)
	return true
}

fn dungeon_solid(id int) bool {
	return id != air.id && !fluid_id(id)
}

fn dungeon_fits(c &Chunk, cx int, y int, cz int, rx int, rz int) bool {
	mut openings := 0
	for dx := -rx - 1; dx <= rx + 1; dx++ {
		for dz := -rz - 1; dz <= rz + 1; dz++ {
			x := cx + dx
			z := cz + dz
			if !dungeon_solid(c.block_id(x, y - 1, z)) || !dungeon_solid(c.block_id(x, y + 4, z)) {
				return false
			}
			wall := dx == -rx - 1 || dx == rx + 1 || dz == -rz - 1 || dz == rz + 1
			if wall && c.block_id(x, y, z) == air.id && c.block_id(x, y + 1, z) == air.id {
				openings++
			}
		}
	}
	return openings >= 1 && openings <= 5
}

fn build_dungeon(mut c Chunk, cx int, y int, cz int, rx int, rz int, mut r Random) {
	for dx := -rx - 1; dx <= rx + 1; dx++ {
		for dz := -rz - 1; dz <= rz + 1; dz++ {
			x := cx + dx
			z := cz + dz
			wall := dx == -rx - 1 || dx == rx + 1 || dz == -rz - 1 || dz == rz + 1
			for dy := -1; dy <= 4; dy++ {
				yy := y + dy
				if dy == -1 {
					floor := if r.next_bounded_int(4) != 0 {
						mossy_cobblestone
					} else {
						cobblestone
					}
					c.set_block(x, yy, z, floor)
				} else if !wall && dy < 4 {
					c.set_block(x, yy, z, air)
				} else if dungeon_solid(c.block_id(x, yy, z)) {
					c.set_block(x, yy, z, cobblestone)
				}
			}
		}
	}
	place_dungeon_chests(mut c, cx, y, cz, rx, rz, mut r)
	c.set_block(cx, y, cz, mob_spawner)
}

// place_dungeon_chests puts chests against a wall, never in a corner or an
// opening, trying a few spots for each.
fn place_dungeon_chests(mut c Chunk, cx int, y int, cz int, rx int, rz int, mut r Random) {
	for _ in 0 .. 2 {
		for _ in 0 .. 3 {
			x := cx + r.next_range(-rx, rx)
			z := cz + r.next_range(-rz, rz)
			if c.block_id(x, y, z) != air.id {
				continue
			}
			mut walls := 0
			for d in horizontal_offsets {
				if dungeon_solid(c.block_id(x + d[0], y, z + d[1])) {
					walls++
				}
			}
			if walls == 1 {
				c.set_block(x, y, z, chest_south)
				break
			}
		}
	}
}
