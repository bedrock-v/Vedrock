module generator

import math

fn spawn_ring(ring int) [][]int {
	if ring == 0 { return [[0, 0]] }
	mut out := [][]int{cap: ring * 8}
	for d in -ring .. ring + 1 {
		out << [d, -ring]
		out << [d, ring]
	}
	for d in -ring + 1 .. ring {
		out << [-ring, d]
		out << [ring, d]
	}
	return out
}

// Structures span chunks but chunks generate one at a time and in any order,
// so nothing is stored between them. Every chunk works out which structure
// starts could reach it, lays each one out again from the seed and places only
// the part of every piece that falls inside itself. Pieces therefore have to
// be pure functions of their own fields: any randomness comes from a seed the
// piece carries, never from a stream shared with the chunk.

// BoundingBox is an inclusive box in world block coordinates.
pub struct BoundingBox {
pub:
	min_x int
	min_y int
	min_z int
	max_x int
	max_y int
	max_z int
}

pub fn (b BoundingBox) intersects(o BoundingBox) bool {
	return b.min_x <= o.max_x && b.max_x >= o.min_x && b.min_y <= o.max_y && b.max_y >= o.min_y
		&& b.min_z <= o.max_z && b.max_z >= o.min_z
}

pub fn (b BoundingBox) contains(x int, y int, z int) bool {
	return x >= b.min_x && x <= b.max_x && y >= b.min_y && y <= b.max_y && z >= b.min_z
		&& z <= b.max_z
}

pub fn (b BoundingBox) center_x() int {
	return (b.min_x + b.max_x) / 2
}

pub fn (b BoundingBox) center_z() int {
	return (b.min_z + b.max_z) / 2
}

// encompass is the smallest box holding both b and o.
pub fn (b BoundingBox) encompass(o BoundingBox) BoundingBox {
	return BoundingBox{
		min_x: min_int(b.min_x, o.min_x)
		min_y: min_int(b.min_y, o.min_y)
		min_z: min_int(b.min_z, o.min_z)
		max_x: max_int(b.max_x, o.max_x)
		max_y: max_int(b.max_y, o.max_y)
		max_z: max_int(b.max_z, o.max_z)
	}
}

fn min_int(a int, b int) int {
	return if a < b { a } else { b }
}

fn max_int(a int, b int) int {
	return if a > b { a } else { b }
}

// ChunkArea translates world coordinates into one chunk and drops anything
// outside it, so a piece can write itself whole from every chunk it crosses.
pub struct ChunkArea {
pub:
	chunk_x int
	chunk_z int
	bounds  BoundingBox
}

pub fn new_chunk_area(c &Chunk, chunk_x int, chunk_z int) ChunkArea {
	return ChunkArea{
		chunk_x: chunk_x
		chunk_z: chunk_z
		bounds:  BoundingBox{
			min_x: chunk_x * 16
			min_y: c.min_y
			min_z: chunk_z * 16
			max_x: chunk_x * 16 + 15
			max_y: c.top_y()
			max_z: chunk_z * 16 + 15
		}
	}
}

pub fn (a ChunkArea) set(mut c Chunk, x int, y int, z int, b Block) {
	if a.bounds.contains(x, y, z) {
		c.set_block(x - a.bounds.min_x, y, z - a.bounds.min_z, b)
	}
}

// get is the block at a world position, or none outside this chunk.
pub fn (a ChunkArea) get(c &Chunk, x int, y int, z int) ?int {
	if !a.bounds.contains(x, y, z) {
		return none
	}
	return c.block_id(x - a.bounds.min_x, y, z - a.bounds.min_z)
}

pub fn (a ChunkArea) fill(mut c Chunk, box BoundingBox, b Block) {
	for x in max_int(box.min_x, a.bounds.min_x) .. min_int(box.max_x, a.bounds.max_x) + 1 {
		for z in max_int(box.min_z, a.bounds.min_z) .. min_int(box.max_z, a.bounds.max_z) + 1 {
			for y in max_int(box.min_y, a.bounds.min_y) .. min_int(box.max_y, a.bounds.max_y) + 1 {
				c.set_block(x - a.bounds.min_x, y, z - a.bounds.min_z, b)
			}
		}
	}
}

// fill_down extends a foundation of b below x, y, z until it meets solid
// ground, at most depth blocks.
pub fn (a ChunkArea) fill_down(mut c Chunk, x int, y int, z int, depth int, b Block) {
	for yy := y; yy > y - depth; yy-- {
		id := a.get(c, x, yy, z) or { return }
		if id != air.id && !fluid_id(id) && !generated_plant(id) {
			return
		}
		a.set(mut c, x, yy, z, b)
	}
}

// surface is the highest solid block of a world column inside this chunk.
pub fn (a ChunkArea) surface(c &Chunk, x int, z int) ?int {
	if !a.bounds.contains(x, a.bounds.min_y, z) {
		return none
	}
	for y := a.bounds.max_y; y > a.bounds.min_y; y-- {
		id := c.block_id(x - a.bounds.min_x, y, z - a.bounds.min_z)
		if id != air.id && !foliage_id(id) && !generated_plant(id) {
			return y
		}
	}
	return none
}

// StructurePiece is one box of a structure: a room, a corridor, a house.
pub interface StructurePiece {
	bounds() BoundingBox
	place(mut c Chunk, area ChunkArea)
}

// StructureStart is a laid out structure: every piece it is made of and the
// box around all of them.
pub struct StructureStart {
pub:
	name   string
	bounds BoundingBox
	pieces []StructurePiece
}

pub fn new_structure_start(name string, pieces []StructurePiece) StructureStart {
	mut bounds := pieces[0].bounds()
	for p in pieces {
		bounds = bounds.encompass(p.bounds())
	}
	return StructureStart{
		name:   name
		bounds: bounds
		pieces: pieces
	}
}

// StructureContext is what a structure may ask about terrain it hasn't been
// handed a chunk for. height is the top solid block of a column before any
// population, which is the same answer from every chunk.
pub struct StructureContext {
pub:
	seed   i64
	height fn (x int, z int) int @[required]
	biome  fn (x int, z int) int @[required]
}

// StructurePlacement spreads starts over the world: the world is cut into
// regions spacing chunks wide and each region gets one candidate chunk, kept
// at least separation chunks away from the next region's. chance thins the
// candidates out. reach is how many chunks a laid out structure may extend
// past its start chunk; nothing further away is ever asked to place it.
pub struct StructurePlacement {
pub:
	spacing    int = 32
	separation int = 8
	salt       u64
	chance     f64 = 1.0
	reach      int = 1
}

fn floor_div(a int, b int) int {
	q := a / b
	return if (a % b != 0) && ((a < 0) != (b < 0)) { q - 1 } else { q }
}

// candidate is the chunk a region's start would be in, or none when chance
// skips the region.
pub fn (p StructurePlacement) candidate(seed i64, region_x int, region_z int) ?(int, int) {
	mut r := new_random_wide(seed_mask(seed) ^ p.salt ^ (u64(u32(region_x)) << 32) ^ u64(u32(region_z)) * 0x9e3779b9)
	span := p.spacing - p.separation
	cx := region_x * p.spacing + r.next_bounded_int(span)
	cz := region_z * p.spacing + r.next_bounded_int(span)
	if p.chance < 1.0 && r.next_float() >= p.chance {
		return none
	}
	return cx, cz
}

// Structure lays out one kind of structure.
pub interface Structure {
	name() string
	placement() StructurePlacement
	// start lays out the structure starting in chunk_x, chunk_z, or none when
	// the site doesn't suit it. Same arguments, same layout, every time.
	start(ctx StructureContext, chunk_x int, chunk_z int) ?StructureStart
}

// structure_starts_near lists every start of s whose start chunk lies within
// reach of chunk_x, chunk_z.
fn structure_starts_near(s Structure, ctx StructureContext, chunk_x int, chunk_z int) []StructureStart {
	p := s.placement()
	mut out := []StructureStart{}
	if p.spacing <= p.separation {
		return out
	}
	for rx in floor_div(chunk_x - p.reach, p.spacing) .. floor_div(chunk_x + p.reach, p.spacing) + 1 {
		for rz in floor_div(chunk_z - p.reach, p.spacing) .. floor_div(chunk_z + p.reach, p.spacing) + 1 {
			sx, sz := p.candidate(ctx.seed, rx, rz) or { continue }
			if math.abs(sx - chunk_x) > p.reach || math.abs(sz - chunk_z) > p.reach {
				continue
			}
			if start := s.start(ctx, sx, sz) {
				out << start
			}
		}
	}
	return out
}

// place_structures writes into c every piece of every structure that reaches it.
pub fn place_structures(mut c Chunk, chunk_x int, chunk_z int, structures []Structure, ctx StructureContext) {
	area := new_chunk_area(c, chunk_x, chunk_z)
	for s in structures {
		for start in structure_starts_near(s, ctx, chunk_x, chunk_z) {
			if !start.bounds.intersects(area.bounds) {
				continue
			}
			for piece in start.pieces {
				if piece.bounds().intersects(area.bounds) {
					piece.place(mut c, area)
				}
			}
		}
	}
}

// locate_structure searches outward from chunk_x, chunk_z, region ring by
// region ring, for the nearest start of s. It answers the start's centre in
// block coordinates.
pub fn locate_structure(s Structure, ctx StructureContext, chunk_x int, chunk_z int, max_rings int) ?(int, int) {
	p := s.placement()
	if p.spacing <= p.separation {
		return none
	}
	origin_x := floor_div(chunk_x, p.spacing)
	origin_z := floor_div(chunk_z, p.spacing)
	for ring in 0 .. max_rings + 1 {
		mut best := ?StructureStart(none)
		mut best_dist := i64(0)
		for pos in spawn_ring(ring) {
			sx, sz := p.candidate(ctx.seed, origin_x + pos[0], origin_z + pos[1]) or { continue }
			start := s.start(ctx, sx, sz) or { continue }
			dx := i64(start.bounds.center_x() - chunk_x * 16)
			dz := i64(start.bounds.center_z() - chunk_z * 16)
			dist := dx * dx + dz * dz
			if best == none || dist < best_dist {
				best = start
				best_dist = dist
			}
		}
		if found := best {
			return found.bounds.center_x(), found.bounds.center_z()
		}
	}
	return none
}

// piece_random seeds a piece's own random source from the world seed and the
// piece's corner, so every chunk it crosses rolls the same values.
fn piece_random(seed i64, salt u64, b BoundingBox) Random {
	return new_random_wide(seed_mask(seed) ^ salt ^ (u64(u32(b.min_x)) << 32) ^ u64(u32(b.min_z)) * 0x85ebca6b ^ u64(u32(b.min_y)) * 0xc2b2ae35)
}

fn generated_plant(id int) bool {
	return id in [short_grass.id, fern.id, tall_grass_lower.id, tall_grass_upper.id,
		large_fern_lower.id, large_fern_upper.id, rose_bush_lower.id, rose_bush_upper.id,
		lilac_lower.id, lilac_upper.id, dandelion.id, poppy.id, azure_bluet.id, oxeye_daisy.id,
		cornflower.id, blue_orchid.id, brown_mushroom.id, red_mushroom.id, deadbush.id, snow.id]
}
