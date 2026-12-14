module world

import rand
import math
import server.world.block

// Flammability is how readily a block takes part in a fire. encouragement is
// how strongly it draws fire into the air next to it, flammability how likely
// it is to burn away once fire touches it and lava_flammable whether lava sets
// it alight too.
pub struct Flammability {
pub:
	encouragement  int
	flammability   int
	lava_flammable bool
}

const wood_kinds = ['oak', 'spruce', 'birch', 'jungle', 'acacia', 'mangrove', 'cherry', 'bamboo',
	'pale_oak']

fn is_wooden(name string) bool {
	if name.contains('crimson') || name.contains('warped') {
		return false
	}
	for kind in wood_kinds {
		if name.contains(kind) {
			return true
		}
	}
	return false
}

// flammability returns how a block identified by name burns, or none when
// fire leaves it alone. Matching is by name family rather than per block so
// every colour and wood variant is covered without listing them.
pub fn flammability(name string) ?Flammability {
	match name {
		'minecraft:tnt' {
			return Flammability{15, 100, true}
		}
		'minecraft:bookshelf', 'minecraft:chiseled_bookshelf' {
			return Flammability{30, 20, true}
		}
		'minecraft:hay_block', 'minecraft:target' {
			return Flammability{60, 20, true}
		}
		'minecraft:vine', 'minecraft:short_grass', 'minecraft:tall_grass', 'minecraft:fern',
		'minecraft:large_fern', 'minecraft:deadbush', 'minecraft:sweet_berry_bush' {
			return Flammability{60, 100, true}
		}
		'minecraft:coal_block' {
			return Flammability{5, 5, false}
		}
		'minecraft:dried_kelp_block' {
			return Flammability{30, 60, false}
		}
		'minecraft:scaffolding' {
			return Flammability{60, 60, false}
		}
		else {}
	}
	if name.ends_with('_wool') || name.ends_with('_leaves') {
		return Flammability{30, 60, true}
	}
	if name.ends_with('_carpet') {
		return Flammability{60, 20, true}
	}
	if !is_wooden(name) {
		return none
	}
	if name.ends_with('_log') || name.ends_with('_wood') || name.ends_with('_block') {
		return Flammability{5, 5, false}
	}
	if name.ends_with('_planks') || name.ends_with('_stairs') || name.ends_with('_slab')
		|| name.ends_with('_fence') || name.ends_with('_fence_gate') {
		return Flammability{5, 20, true}
	}
	return none
}

fn (tx &Tx) name_at(pos BlockPos) string {
	id := tx.block(pos, 0) or { return '' }
	return tx.world.blocks.state(id).name
}

pub fn (mut tx Tx) ignite(pos BlockPos) bool {
	name := tx.name_at(pos)
	if name == 'minecraft:tnt' {
		tx.summon('tnt', pos) or { return false }
		tx.set_block(pos, 0, tx.world.blocks.air) or { return false }
		return true
	}
	if name != 'minecraft:air' { return false }
	if tx.light_portal(pos) { return true }
	if tx.name_at(pos.side(0)) in ['', 'minecraft:air'] { return false }
	id := tx.world.blocks.id(block.State{'minecraft:fire', [block.Property{'age', block.Value(i32(0))}]}) or { return false }
	tx.set_block(pos, 0, id) or { return false }
	return true
}

fn (mut tx Tx) tick_fire(pos BlockPos, id int) {
	s := tx.world.blocks.state(u32(id))
	age := property(s, 'age')
	base := tx.name_at(pos.side(0))
	eternal := base in ['minecraft:netherrack', 'minecraft:magma']
	if !eternal && (age >= 15 || base == 'minecraft:air' || tx.weather() != .clear) {
		tx.set_block(pos, 0, tx.world.blocks.air) or {}
		return
	}
	for f in 0 .. 6 {
		n := pos.side(f)
		fuel := flammability(tx.name_at(n)) or { continue }
		if (rand.intn(300) or { continue }) < fuel.flammability {
			if tx.name_at(n) == 'minecraft:tnt' {
				tx.ignite(n)
			} else {
				tx.set_block(n, 0, tx.world.blocks.air) or {}
			}
		} else if (rand.intn(100) or { continue }) < fuel.encouragement {
			tx.ignite(n.side(1))
		}
	}
	if age < 15 {
		next := with_signal(id, 'age', age + 1) or { return }
		tx.set_block(pos, 0, u32(next)) or {}
	} else {
		tx.schedule(pos, id, 30)
	}
}

fn (mut tx Tx) explode(center [3]f32) {
	pos := at(center)
	for x in -4 .. 5 {
		for y in -4 .. 5 {
			for z in -4 .. 5 {
				if x * x + y * y + z * z > 12 + (rand.intn(5) or { 0 }) { continue }
				p := BlockPos{pos.x + x, pos.y + y, pos.z + z}
				name := tx.name_at(p)
				if name in ['', 'minecraft:air', 'minecraft:bedrock', 'minecraft:obsidian',
					'minecraft:water', 'minecraft:lava', 'minecraft:barrier'] {
					continue
				}
				if name == 'minecraft:tnt' {
					tx.ignite(p)
				} else {
					tx.set_block(p, 0, tx.world.blocks.air) or {}
				}
			}
		}
	}
	for mut e in tx.entities() {
		if mut e is Visitor {
			d := math.sqrtf(distance_sq(center, e.location()))
			if d < 8 { e.hurt(mut tx, (8 - d) * 3, 'blast') }
		} else if mut e is Mob {
			d := math.sqrtf(distance_sq(center, e.position))
			if d < 8 && e.kind.name != 'tnt' {
				e.health -= (8 - d) * 3
				if e.health <= 0 { tx.remove(e.id()) or {} }
			}
		}
	}
}

fn (mut m Mob) tick_snowball(mut tx Tx) {
	m.velocity[1] -= 0.03
	for _ in 0 .. 4 {
		for i in 0 .. 3 { m.position[i] += m.velocity[i] / 4 }
		if m.age > 100 || tx.name_at(at(m.position)) != 'minecraft:air' {
			tx.remove(m.id_) or {}
			return
		}
		for mut e in tx.entities() {
			if mut e is Mob && e.id() != m.id_ && e.kind.name != 'snowball' && distance_sq(e.position, m.position) < 1 {
				if e.kind.name == 'blaze' {
					e.health -= 3
					if e.health <= 0 { tx.remove(e.id()) or {} }
				}
				tx.remove(m.id_) or {}
				return
			}
		}
	}
}
