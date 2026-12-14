module generator

const lake_width = 16
const lake_height = 8
const lake_fluid_layers = 4

// LakeFeature carves a pond out of a few overlapping ellipsoids inside a
// 16x8x16 box. The box is the chunk itself, so a lake never runs into a
// neighbour. underground lakes sit at a random height instead of on the
// surface, and surface_rarity thins out the ones that end up above sea level.
pub struct LakeFeature {
pub:
	fluid          Block
	surface        Block = grass_block
	underground    bool
	sea_level      int = normal_water_height
	surface_rarity int = 1
	min_y          int = 8
	max_y          int = 120
}

pub fn (f LakeFeature) place(mut c Chunk, x int, z int, mut r Random) bool {
	mut base := 0
	if f.underground {
		base = r.next_range(f.min_y, r.next_range(f.min_y, f.max_y))
		if base >= f.sea_level && f.surface_rarity > 1 && r.next_bounded_int(f.surface_rarity) != 0 {
			return false
		}
	} else {
		base = ground_y(c, 8, 8) or { return false }
	}
	base -= lake_fluid_layers
	if base <= c.min_y + 1 || base + lake_height > c.top_y() {
		return false
	}
	mask := lake_mask(mut r)
	if !lake_fits(c, mask, base, f.fluid.id) {
		return false
	}
	fill_lake(mut c, mask, base, f)
	return true
}

fn lake_index(x int, y int, z int) int {
	return (x * lake_width + z) * lake_height + y
}

fn lake_mask(mut r Random) []bool {
	mut mask := []bool{len: lake_width * lake_width * lake_height}
	blobs := r.next_bounded_int(4) + 4
	for _ in 0 .. blobs {
		sx := r.next_float() * 6.0 + 3.0
		sy := r.next_float() * 4.0 + 2.0
		sz := r.next_float() * 6.0 + 3.0
		cx := r.next_float() * (16.0 - sx - 2.0) + 1.0 + sx / 2.0
		cy := r.next_float() * (8.0 - sy - 4.0) + 2.0 + sy / 2.0
		cz := r.next_float() * (16.0 - sz - 2.0) + 1.0 + sz / 2.0
		for lx in 1 .. lake_width - 1 {
			for lz in 1 .. lake_width - 1 {
				for ly in 1 .. lake_height - 1 {
					dx := (f64(lx) - cx) / (sx / 2.0)
					dy := (f64(ly) - cy) / (sy / 2.0)
					dz := (f64(lz) - cz) / (sz / 2.0)
					if dx * dx + dy * dy + dz * dz < 1.0 {
						mask[lake_index(lx, ly, lz)] = true
					}
				}
			}
		}
	}
	return mask
}

fn lake_edge(mask []bool, x int, y int, z int) bool {
	if mask[lake_index(x, y, z)] {
		return false
	}
	return (x < lake_width - 1 && mask[lake_index(x + 1, y, z)])
		|| (x > 0 && mask[lake_index(x - 1, y, z)])
		|| (z < lake_width - 1 && mask[lake_index(x, y, z + 1)])
		|| (z > 0 && mask[lake_index(x, y, z - 1)])
		|| (y < lake_height - 1 && mask[lake_index(x, y + 1, z)])
		|| (y > 0 && mask[lake_index(x, y - 1, z)])
}

fn fluid_id(id int) bool {
	return id == water.id || id == lava.id
}

// lake_fits refuses a lake that would spill: liquid touching its rim above
// the fluid line, or anything but solid ground or the same fluid holding it
// in below.
fn lake_fits(c &Chunk, mask []bool, base int, fluid int) bool {
	for x in 0 .. lake_width {
		for z in 0 .. lake_width {
			for y in 0 .. lake_height {
				if !lake_edge(mask, x, y, z) {
					continue
				}
				id := c.block_id(x, base + y, z)
				if y >= lake_fluid_layers && fluid_id(id) {
					return false
				}
				if y < lake_fluid_layers && id != fluid && (id == air.id || fluid_id(id)) {
					return false
				}
			}
		}
	}
	return true
}

fn fill_lake(mut c Chunk, mask []bool, base int, f LakeFeature) {
	for x in 0 .. lake_width {
		for z in 0 .. lake_width {
			for y in 0 .. lake_height {
				if !mask[lake_index(x, y, z)] {
					continue
				}
				if y < lake_fluid_layers {
					c.set_block(x, base + y, z, f.fluid)
				} else {
					c.set_block(x, base + y, z, air)
				}
			}
		}
	}
	for x in 0 .. lake_width {
		for z in 0 .. lake_width {
			for y in lake_fluid_layers .. lake_height {
				if mask[lake_index(x, y, z)] && c.block_id(x, base + y - 1, z) == dirt.id {
					c.set_block(x, base + y - 1, z, f.surface)
				}
			}
		}
	}
	if f.fluid.id == lava.id {
		wall_lava_lake(mut c, mask, base)
	}
}

// wall_lava_lake turns the rim of a lava lake to stone so it doesn't sit on
// grass or dirt.
fn wall_lava_lake(mut c Chunk, mask []bool, base int) {
	for x in 0 .. lake_width {
		for z in 0 .. lake_width {
			for y in 0 .. lake_fluid_layers {
				if !lake_edge(mask, x, y, z) {
					continue
				}
				id := c.block_id(x, base + y, z)
				if id != air.id && !fluid_id(id) {
					c.set_block(x, base + y, z, stone)
				}
			}
		}
	}
}

// SpringFeature puts a single fluid source into a stone wall: stone above,
// below and on three sides, the fourth side open.
pub struct SpringFeature {
pub:
	fluid Block
	min_y int = 8
	max_y int = 120
}

pub fn (f SpringFeature) place(mut c Chunk, x int, z int, mut r Random) bool {
	if x < 1 || x > 14 || z < 1 || z > 14 {
		return false
	}
	y := r.next_range(f.min_y, r.next_range(f.min_y, f.max_y))
	if y <= c.min_y || y >= c.top_y() {
		return false
	}
	if c.block_id(x, y + 1, z) != stone.id || c.block_id(x, y - 1, z) != stone.id {
		return false
	}
	here := c.block_id(x, y, z)
	if here != air.id && here != stone.id {
		return false
	}
	mut stone_sides := 0
	mut open_sides := 0
	for d in horizontal_offsets {
		id := c.block_id(x + d[0], y, z + d[1])
		if id == stone.id {
			stone_sides++
		} else if id == air.id {
			open_sides++
		}
	}
	if stone_sides != 3 || open_sides != 1 {
		return false
	}
	c.set_block(x, y, z, f.fluid)
	return true
}
