module world

import server.world.block

const portal_max_size = 21

pub fn (tx &Tx) portal(pos BlockPos) bool {
	return tx.name_at(pos) == 'minecraft:portal'
}

pub fn (mut tx Tx) arrival_portal(pos BlockPos) bool {
	if tx.portal(pos) { return true }
	if tx.name_at(pos) == '' { return false }
	obsidian := tx.world.blocks.first('minecraft:obsidian') or { return false }
	for x in -1 .. 3 {
		for y in -1 .. 4 {
			p := BlockPos{pos.x + x, pos.y + y, pos.z}
			if tx.name_at(p) == '' { return false }
			if y >= 0 && tx.name_at(p) !in ['minecraft:air', 'minecraft:obsidian', 'minecraft:portal'] {
				return false
			}
		}
	}
	for x in -1 .. 3 {
		for y in -1 .. 4 {
			id := if x in [-1, 2] || y in [-1, 3] { obsidian } else { tx.world.blocks.air }
			tx.set_block(BlockPos{pos.x + x, pos.y + y, pos.z}, 0, id) or { return false }
		}
	}
	return tx.light_portal(pos)
}

fn block_at(tx &Tx, x int, y int, z int) int {
	return BlockPos{x, y, z}.id(tx)
}

fn (mut tx Tx) light_portal(pos BlockPos) bool {
	for axis in [true, false] {
		cells := portal_frame(tx, pos, axis)
		if cells.len == 0 { continue }
		dir := if axis { 'x' } else { 'z' }
		id := tx.world.blocks.id(block.State{'minecraft:portal', [block.Property{'portal_axis', block.Value(dir)}]}) or { return false }
		for p in cells { tx.set_block(p, 0, id) or { return false } }
		return true
	}
	return false
}

// portal_frame returns the inside of a complete frame through pos, empty when there is none.
fn portal_frame(tx &Tx, pos BlockPos, axis_x bool) []BlockPos {
	air := int(tx.world.blocks.air)
	obsidian := int(tx.world.blocks.first('minecraft:obsidian') or { return [] })
	dx := if axis_x { 1 } else { 0 }
	dz := if axis_x { 0 } else { 1 }
	if block_at(tx, pos.x, pos.y, pos.z) != air {
		return []
	}
	mut y := pos.y
	for block_at(tx, pos.x, y - 1, pos.z) == air {
		y--
		if pos.y - y >= portal_max_size {
			return []
		}
	}
	mut left := 0
	for block_at(tx, pos.x - dx * (left + 1), y, pos.z - dz * (left + 1)) == air {
		left++
		if left >= portal_max_size {
			return []
		}
	}
	x0 := pos.x - dx * left
	z0 := pos.z - dz * left
	mut width := 0
	for block_at(tx, x0 + dx * width, y, z0 + dz * width) == air {
		width++
		if width > portal_max_size {
			return []
		}
	}
	if width < 2 {
		return []
	}
	for i in 0 .. width {
		if block_at(tx, x0 + dx * i, y - 1, z0 + dz * i) != obsidian {
			return []
		}
	}
	mut cells := []BlockPos{}
	for height := 0; height <= portal_max_size; height++ {
		row := y + height
		mut solid := 0
		for i in 0 .. width {
			id := block_at(tx, x0 + dx * i, row, z0 + dz * i)
			if id == obsidian {
				solid++
			} else if id != air {
				return []
			}
		}
		if solid == width {
			return if height >= 3 { cells } else { []BlockPos{} }
		}
		if solid != 0 || block_at(tx, x0 - dx, row, z0 - dz) != obsidian
			|| block_at(tx, x0 + dx * width, row, z0 + dz * width) != obsidian {
			return []
		}
		for i in 0 .. width {
			cells << BlockPos{x0 + dx * i, row, z0 + dz * i}
		}
	}
	return []
}
