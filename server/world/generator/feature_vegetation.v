module generator

// Plant is what a patch puts on one block of soil: a single block, or a two
// block plant when upper isn't air.
pub struct Plant {
pub:
	lower Block
	upper Block = air
}

fn (p Plant) tall() bool {
	return p.upper.id != air.id
}

// PatchFeature scatters plants around the rolled column, each on top of one of
// the soil blocks with open air above it.
pub struct PatchFeature {
pub:
	plants []Plant
	soil   []int
	tries  int = 32
	spread int = 7
}

pub fn (f PatchFeature) place(mut c Chunk, x int, z int, mut r Random) bool {
	if f.plants.len == 0 {
		return false
	}
	mut placed := false
	for _ in 0 .. f.tries {
		px, pz := spread_column(x, z, f.spread, mut r) or { continue }
		y := ground_y(c, px, pz) or { continue }
		if c.block_id(px, y, pz) !in f.soil {
			continue
		}
		plant := f.plants[r.next_bounded_int(f.plants.len)]
		if c.id_or_air(px, y + 1, pz) != air.id || y + 1 > c.top_y() {
			continue
		}
		if plant.tall() {
			if y + 2 > c.top_y() || c.id_or_air(px, y + 2, pz) != air.id {
				continue
			}
			c.set_block(px, y + 2, pz, plant.upper)
		}
		c.set_block(px, y + 1, pz, plant.lower)
		placed = true
	}
	return placed
}

// StackFeature grows a plant that stacks on itself, like cactus and sugar
// cane. near_water wants a water block beside the soil, clear_sides wants
// nothing touching the plant on any side.
pub struct StackFeature {
pub:
	block       Block
	soil        []int
	min_height  int = 1
	max_height  int = 3
	tries       int = 10
	spread      int = 3
	near_water  bool
	clear_sides bool
}

pub fn (f StackFeature) place(mut c Chunk, x int, z int, mut r Random) bool {
	mut placed := false
	for _ in 0 .. f.tries {
		px, pz := spread_column(x, z, f.spread, mut r) or { continue }
		y := ground_y(c, px, pz) or { continue }
		if c.block_id(px, y, pz) !in f.soil {
			continue
		}
		if f.near_water && !beside(c, px, y, pz, water.id) {
			continue
		}
		height := r.next_range(f.min_height, f.max_height)
		for h in 1 .. height + 1 {
			if c.id_or_air(px, y + h, pz) != air.id || y + h > c.top_y() {
				break
			}
			if f.clear_sides && !sides_open(c, px, y + h, pz) {
				break
			}
			c.set_block(px, y + h, pz, f.block)
			placed = true
		}
	}
	return placed
}

// beside reports whether one of the four horizontal neighbours is id. Columns
// past the chunk edge count as not matching.
fn beside(c &Chunk, x int, y int, z int, id int) bool {
	for d in horizontal_offsets {
		nx := x + d[0]
		nz := z + d[1]
		if nx < 0 || nx > 15 || nz < 0 || nz > 15 {
			continue
		}
		if c.block_id(nx, y, nz) == id {
			return true
		}
	}
	return false
}

fn sides_open(c &Chunk, x int, y int, z int) bool {
	for d in horizontal_offsets {
		if c.id_or_air(x + d[0], y, z + d[1]) != air.id {
			return false
		}
	}
	return true
}

const horizontal_offsets = [[1, 0], [-1, 0], [0, 1], [0, -1]]
