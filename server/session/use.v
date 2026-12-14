module session

import math
import bedrock_v.protocol.enums
import bedrock_v.protocol.types
import server.world
import server.world.block
import server.item

fn (mut pl Player) use_item(mut tx world.Tx, action enums.ItemUseInventoryTransactionType, slot int, position types.NetworkBlockPosition, face u8) {
	if pl.game_type == .spectator || slot < 0 || slot >= 9 { return }
	stack := pl.inventory[slot]
	if action == .use && stack.name == 'minecraft:snowball' {
		yaw, pitch := f64(pl.rotation[1]) * math.pi / 180, f64(pl.rotation[0]) * math.pi / 180
		mut ball := tx.summon('snowball', world.at(pl.position)) or { return }
		ball.position = [pl.position[0], pl.position[1] + 1.5, pl.position[2]]!
		ball.velocity = [f32(-math.sin(yaw) * math.cos(pitch) * 1.5), f32(-math.sin(pitch) * 1.5),
			f32(math.cos(yaw) * math.cos(pitch) * 1.5)]!
		pl.consume(slot)
		return
	}
	p := world.BlockPos{position.x, position.y, position.z}
	if !pl.near(p) { return }
	id := tx.block(p, 0) or { return }
	reg := block.vanilla()
	name := reg.state(id).name
	if action == .destroy && pl.game_type == .survival {
		pl.mine(mut tx, p, name, slot)
		return
	}
	if action == .destroy && pl.game_type == .creative && id != reg.air {
		if name.ends_with('shulker_box') {
			c := tx.container(p) or { return }
			if c.slots.any(it.count > 0) {
				box := tx.stack(name, 1) or { return }
				pl.receive(item.Stack{ ...box, contents: c.slots.clone() }) or { return }
			}
		}
		tx.set_block(p, 0, reg.air) or { return }
		pl.record(.block_broken, name)
		return
	}
	if action != .place || face > 5 { return }
	if pl.container(mut tx, p) != none || tx.interact_device(p) {
		if pl.container(mut tx, p) != none { pl.open_window(mut tx, position) }
		return
	}
	if pl.game_type == .adventure || stack.count <= 0 { return }
	offset := [[0, -1, 0]!, [0, 1, 0]!, [0, 0, -1]!, [0, 0, 1]!, [-1, 0, 0]!, [1, 0, 0]!]
	d := offset[face]
	target := world.BlockPos{p.x + d[0], p.y + d[1], p.z + d[2]}
	if stack.name == 'minecraft:flint_and_steel' {
		if tx.ignite(if name == 'minecraft:tnt' { p } else { target }) && pl.game_type != .creative {
			pl.inventory[slot] = stack.wear(1)
			pl.sync_inventory()
		}
		return
	}
	if stack.name.ends_with('_boat') || stack.name == 'minecraft:minecart' {
		vehicle := if stack.name == 'minecraft:minecart' { 'minecart' } else { 'boat' }
		dest := if vehicle == 'minecart' { p } else { target }
		if !tx.vehicle_path(vehicle, dest) { return }
		tx.summon(vehicle, dest) or { return }
	} else {
		if (tx.block(target, 0) or { return }) != reg.air || target == world.at(pl.position) {
			return
		}
		place := match stack.name {
			'minecraft:redstone' { 'minecraft:redstone_wire' }
			'minecraft:repeater' { 'minecraft:unpowered_repeater' }
			else { stack.name }
		}
		placed := reg.by_hash(stack.block_hash) or { reg.first(place) or { return } }
		tx.set_block(target, 0, placed) or { return }
		if stack.contents.len == 27 && stack.name.ends_with('shulker_box') {
			mut c := tx.container(target) or { return }
			c.slots = stack.contents.clone()
			c.revision++
			if pl.game_type == .creative {
				pl.inventory[slot] = item.Stack{}
				pl.sync_inventory()
			}
		}
		pl.record(.block_placed, place)
	}
	pl.consume(slot)
}

fn (mut pl Player) consume(slot int) {
	if pl.game_type == .creative { return }
	stack := pl.inventory[slot]
	pl.inventory[slot] = stack.resized(stack.count - 1)
	pl.sync_inventory()
}

pub fn (mut pl Player) tick(mut tx world.Tx, current i64) {
	if current % 10 != 0 || !tx.game_rules().fire_damage { return }
	id := tx.block(world.at(pl.position), 0) or { return }
	if block.vanilla().state(id).name in ['minecraft:fire', 'minecraft:lava'] {
		pl.hurt(mut tx, 2, 'fire')
	}
}
