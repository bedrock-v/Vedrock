module world

import math
import server.world.chunk

fn (mut tx Tx) tick_thunder() {
	for e in tx.entities() {
		if e is Visitor {
			if tx.weather_random(100000) >= 49 { continue }
			base := at(e.location())
			x := (base.x & ~15) + tx.weather_random(112) - 48
			z := (base.z & ~15) + tx.weather_random(112) - 48
			col := tx.world.chunks[column_key(chunk_of(BlockPos{x, 0, z}))] or { continue }
			for y := chunk.max_y; y >= chunk.min_y; y-- {
				if col.chunk.block(x & 15, y, z & 15, 0) == tx.world.blocks.air { continue }
				// Deserts, ice plains and snowy taiga have no rain.
				if col.chunk.biome(x & 15, y, z & 15) !in [u32(2), 12, 30] {
					tx.summon('lightning_bolt', BlockPos{x, y + 1, z}) or { break }
				}
				break
			}
		}
	}
}

fn near_strike(pos [3]f32, center [3]f32) bool {
	return math.abs(pos[0] - center[0]) <= 3 && math.abs(pos[2] - center[2]) <= 3 && pos[1] >= center[1] - 3 && pos[1] <= center[1] + 9
}

fn (mut tx Tx) strike(center [3]f32) {
	for mut e in tx.entities() {
		if mut e is Visitor {
			if near_strike(e.location(), center) { e.hurt(mut tx, 5, 'lightning') }
		} else if mut e is Mob {
			if !near_strike(e.position, center) || e.kind.name in ['lightning_bolt', 'item', 'xp_orb',
				'snowball', 'tnt'] {
				continue
			}
			if e.kind.name in ['pig', 'villager_v2'] {
				name := if e.kind.name == 'pig' { 'zombie_pigman' } else { 'witch' }
				mut replacement := tx.summon(name, at(e.position)) or { continue }
				replacement.position = e.position
				replacement.natural = e.natural
				tx.remove(e.id()) or {}
				continue
			}
			e.health -= 5
			if e.health <= 0 { tx.remove(e.id()) or {} }
		}
	}
	pos := at(center)
	if tx.world.rules.do_fire_tick && tx.name_at(pos.side(0)) !in ['minecraft:water',
		'minecraft:flowing_water', 'minecraft:lava', 'minecraft:flowing_lava'] {
		tx.ignite(pos)
	}
}
