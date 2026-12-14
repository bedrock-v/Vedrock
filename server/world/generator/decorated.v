module generator

import server.world
import server.world.chunk

const normal_water_height = 63
const plains_biome_id = int(chunk.plains_biome)

pub struct Chunk {
	min_y          int = chunk.min_y
	subchunk_count int = chunk.overworld_sections
mut:
	column &chunk.Chunk
}

pub fn (c &Chunk) block_id(x int, y int, z int) int {
	if !c.in_bounds(x, y, z) { return air.id }
	return int(c.column.block(x, y, z, 0))
}

pub fn (mut c Chunk) set_block(x int, y int, z int, b Block) {
	if c.in_bounds(x, y, z) { c.column.set_block(x, y, z, 0, u32(b.id)) }
}

fn seed_mask(seed i64) u64 {
	if seed == 0 { return 0 }
	mut z := u64(seed) + u64(0x9e3779b97f4a7c15)
	z = (z ^ (z >> 30)) * u64(0xbf58476d1ce4e5b9)
	z = (z ^ (z >> 27)) * u64(0x94d049bb133111eb)
	return z ^ (z >> 31)
}

pub struct Decorated {
pub:
	base       world.Generator
	seed       i64
	terrain    Decorator = new_normal_terrain_decorator()
	vegetation Decorator = new_normal_vegetation_decorator()
	structures []Structure
	context    ?StructureContext
}

pub fn (g Decorated) default_spawn() world.BlockPos {
	return g.base.default_spawn()
}

pub fn (g Decorated) generate_chunk(pos chunk.Pos, mut c chunk.Chunk) {
	g.base.generate_chunk(pos, mut c)
	mut column := Chunk{ column: unsafe { &c } }
	mut rng := new_random_wide(seed_mask(g.seed) ^ (u64(u32(pos.x)) << 32) ^ u64(u32(pos.z)) * 0x9e3779b9)
	biome := int(c.biome(8, 63, 8))
	g.terrain.decorate(mut column, biome, mut rng)
	g.vegetation.decorate(mut column, biome, mut rng)
	if ctx := g.context {
		place_structures(mut column, pos.x, pos.z, g.structures, ctx)
	}
}
