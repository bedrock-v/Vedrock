module generator

// Feature is one thing a Decorator places while a chunk is populated. x and z
// are the local column the decorator rolled; the feature picks its own height
// and reports whether it placed anything. Features stay inside the chunk they
// are given, so a chunk decorates the same way whatever its neighbours hold.
pub interface Feature {
	place(mut c Chunk, x int, z int, mut r Random) bool
}

// FeatureEntry is how hard a decorator tries one feature: count rolls per
// chunk, in one out of every rarity chunks.
pub struct FeatureEntry {
pub:
	feature Feature
	count   int = 1
	rarity  int = 1
}

// Decorator holds the feature list each biome is populated with. A biome
// without its own list gets fallback. Custom generators build their own and
// call decorate from their populate step.
pub struct Decorator {
pub mut:
	biomes   map[int][]FeatureEntry
	fallback []FeatureEntry
}

pub fn (d &Decorator) features_for(biome int) []FeatureEntry {
	return d.biomes[biome] or { d.fallback }
}

// decorate runs biome's features over c in list order.
pub fn (d &Decorator) decorate(mut c Chunk, biome int, mut r Random) {
	for entry in d.features_for(biome) {
		if entry.rarity > 1 && r.next_bounded_int(entry.rarity) != 0 {
			continue
		}
		for _ in 0 .. entry.count {
			x := r.next_bounded_int(16)
			z := r.next_bounded_int(16)
			entry.feature.place(mut c, x, z, mut r)
		}
	}
}

fn (c &Chunk) top_y() int {
	return c.min_y + c.subchunk_count * 16 - 1
}

fn (c &Chunk) in_bounds(x int, y int, z int) bool {
	return x >= 0 && x <= 15 && z >= 0 && z <= 15 && y >= c.min_y && y <= c.top_y()
}

fn (c &Chunk) id_or_air(x int, y int, z int) int {
	if !c.in_bounds(x, y, z) {
		return air.id
	}
	return c.block_id(x, y, z)
}

fn foliage_id(id int) bool {
	return id == oak_leaves.id || id == spruce_leaves.id
}

// ground_y is the highest block of a local column that a plant could stand
// on: air and leaves are looked through so plants still grow under trees.
fn ground_y(c &Chunk, x int, z int) ?int {
	for y := c.top_y(); y > c.min_y; y-- {
		id := c.block_id(x, y, z)
		if id != air.id && !foliage_id(id) {
			return y
		}
	}
	return none
}

// spread_column jitters a local column by up to spread blocks either way, or
// none when that lands outside the chunk.
fn spread_column(x int, z int, spread int, mut r Random) ?(int, int) {
	px := x + r.next_bounded_int(spread + 1) - r.next_bounded_int(spread + 1)
	pz := z + r.next_bounded_int(spread + 1) - r.next_bounded_int(spread + 1)
	if px < 0 || px > 15 || pz < 0 || pz > 15 {
		return none
	}
	return px, pz
}
