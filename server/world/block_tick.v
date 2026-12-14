module world

import math

struct BlockTick {
	pos BlockPos
	id  int
	due i64
}

fn (mut tx Tx) schedule(pos BlockPos, id int, delay int) {
	key := container_key(pos)
	due := tx.world.current_tick + delay
	if prior := tx.world.block_ticks[key] {
		if prior.id == id && prior.due <= due { return }
	}
	tx.world.block_ticks[key] = BlockTick{pos, id, due}
}

fn (mut tx Tx) notify_blocks(pos BlockPos) {
	for dx in -2 .. 3 {
		for dy in -2 .. 3 {
			for dz in -2 .. 3 {
				if math.abs(dx) + math.abs(dy) + math.abs(dz) > 2 { continue }
				at := BlockPos{pos.x + dx, pos.y + dy, pos.z + dz}
				id := at.id(tx)
				if id < 0 { continue }
				name := tx.world.blocks.state(u32(id)).name
				if name == 'minecraft:fire' && pos == at { tx.schedule(at, id, 30) }
				if name == 'minecraft:tnt' { tx.schedule(at, id, 1) }
				d := device(id) or { continue }
				if d.delay > 0 { tx.schedule(at, id, d.delay) }
			}
		}
	}
}

fn (mut tx Tx) tick_blocks() {
	mut ready := []BlockTick{}
	for _, task in tx.world.block_ticks {
		if task.due <= tx.world.current_tick {
			ready << task
			if ready.len == 2048 { break }
		}
	}
	for task in ready {
		tx.world.block_ticks.delete(container_key(task.pos))
		if task.pos.id(tx) != task.id { continue }
		match tx.name_at(task.pos) {
			'minecraft:fire' {
				if !tx.world.rules.do_fire_tick {
					tx.schedule(task.pos, task.id, 30)
					continue
				}
				tx.tick_fire(task.pos, task.id)
				continue
			}
			'minecraft:tnt' {
				if is_powered(tx, task.pos.x, task.pos.y, task.pos.z) { tx.ignite(task.pos) }
				continue
			}
			else {}
		}
		d := device(task.id) or { continue }
		next := d.next_state(tx, task.pos) or { continue }
		tx.set_block(task.pos, 0, u32(next)) or { continue }
	}
}

pub fn (mut tx Tx) interact_device(pos BlockPos) bool {
	id := pos.id(tx)
	d := device(id) or { return false }
	next := match d.kind {
		.button { with_signal(id, 'button_pressed_bit', 1) or { return false } }
		.lever { with_signal(id, 'open_bit', if d.power > 0 { 0 } else { 1 }) or { return false } }
		.repeater { with_signal(id, 'repeater_delay', (d.delay / 2) % 4) or { return false } }
		else { return false }
	}
	tx.set_block(pos, 0, u32(next)) or { return false }
	return true
}

fn (d RedstoneDevice) next_state(w &Tx, p BlockPos) ?int {
	id := d.block_runtime
	match d.kind {
		.wire { return with_signal(id, 'redstone_signal', wire_power(w, p)) }
		.lamp {
			return renamed_id(id, if redstone_power(w, p.x, p.y, p.z) > 0 {
				'minecraft:lit_redstone_lamp'
			} else {
				'minecraft:redstone_lamp'
			})
		}
		.torch {
			s := p.side(d.face)
			return renamed_id(id, if redstone_power(w, s.x, s.y, s.z) > 0 {
				'minecraft:unlit_redstone_torch'
			} else {
				'minecraft:redstone_torch'
			})
		}
		.button { return with_signal(id, 'button_pressed_bit', 0) }
		.repeater {
			return renamed_id(id, if input_from(w, p, d.face ^ 1, false) > 0 {
				'minecraft:powered_repeater'
			} else {
				'minecraft:unpowered_repeater'
			})
		}
		else { return none }
	}
}
