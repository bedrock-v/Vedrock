module generator

import server.world
import server.world.chunk
import server.world.block

pub struct Nether {}

pub fn (g Nether) default_spawn() world.BlockPos {
	return world.BlockPos{0, 64, 0}
}

pub fn (g Nether) generate_chunk(pos chunk.Pos, mut c chunk.Chunk) {
	rock := block.vanilla().first('minecraft:netherrack') or { return }
	bed := block.vanilla().first('minecraft:bedrock') or { return }
	for x in 0 .. 16 {
		for z in 0 .. 16 {
			for y in 0 .. 128 {
				c.set_biome(x, y, z, 8)
				if y == 0 || y == 127 {
					c.set_block(x, y, z, 0, bed)
				} else if y < 64 || y >= 123 {
					c.set_block(x, y, z, 0, rock)
				}
			}
		}
	}
}
