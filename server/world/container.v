module world

import server.item
import server.world.block

pub struct Container {
pub:
	pos    BlockPos
	kind   string
	second ?BlockPos
pub mut:
	slots    []item.Stack
	revision u64
	burn     int
	total    int
	cook     int
	xp       f32
}

fn container_key(pos BlockPos) string {
	return '${pos.x}/${pos.y}/${pos.z}'
}

fn container_kind(name string) string {
	return name.trim_string_left('minecraft:').trim_string_left('lit_')
}

pub fn (mut tx Tx) stack(name string, count int) !item.Stack {
	tx.ensure_live()
	if count < 1 || count > item.stack_limit(name) || (item.numeric(name) or { 0 }) == 0 {
		return error('Invalid item or count')
	}
	if tx.world.next_stack_id == max_i32 {
		return error('Stack identifiers exhausted')
	}
	tx.world.next_stack_id++
	return item.Stack{ name: name, count: count, id: tx.world.next_stack_id }
}

pub fn (mut tx Tx) container(pos BlockPos) ?&Container {
	id := tx.block(pos, 0)?
	key := container_key(pos)
	if c := tx.world.containers[key] {
		return c
	}
	kind := container_kind(tx.world.blocks.state(id).name)
	size := match kind {
		'furnace', 'blast_furnace', 'smoker' { 3 }
		'chest', 'trapped_chest', 'barrel', 'undyed_shulker_box' { 27 }
		'hopper' { 5 }
		'dropper', 'dispenser' { 9 }
		else {
			if !kind.ends_with('_shulker_box') { return none }
			27
		}
	}
	c := &Container{ pos: pos, kind: kind, slots: []item.Stack{len: size} }
	tx.world.containers[key] = c
	if kind in ['chest', 'trapped_chest'] {
		return tx.pair_chest(c, id)
	}
	return c
}

fn (mut tx Tx) pair_chest(c &Container, id u32) &Container {
	direction := property(tx.world.blocks.state(id), 'minecraft:cardinal_direction')
	lead := match direction {
		2 { 5 }
		3 { 4 }
		4 { 2 }
		else { 3 }
	}
	for face in [lead, lead ^ 1] {
		pos := c.pos.side(face)
		if (tx.block(pos, 0) or { continue }) != id { continue }
		key := container_key(pos)
		other := tx.world.containers[key] or { &Container{ pos: pos, kind: c.kind, slots: []item.Stack{len: 27} } }
		if other.second != none { continue }
		left := if face == lead { other } else { c }
		right := if face == lead { c } else { other }
		mut slots := left.slots.clone()
		slots << right.slots
		pair := &Container{ pos: left.pos, kind: c.kind, second: right.pos, slots: slots, revision: other.revision + 1 }
		tx.world.containers[key] = pair
		tx.world.containers[container_key(c.pos)] = pair
		return pair
	}
	return c
}

fn (mut tx Tx) remove_container(c &Container, pos BlockPos) {
	tx.world.containers.delete(container_key(pos))
	other := c.second or { return }
	remaining := if pos == c.pos { other } else { c.pos }
	start := if pos == c.pos { 27 } else { 0 }
	tx.world.containers[container_key(remaining)] = &Container{
		pos:      remaining
		kind:     c.kind
		slots:    c.slots[start..start + 27].clone()
		revision: c.revision + 1
	}
}

pub fn (c &Container) recipe(name string) ?item.SmeltingRecipe {
	recipe := item.smelting_recipe(name)?
	if (c.kind == 'blast_furnace' && !recipe.ores) || (c.kind == 'smoker' && !recipe.food) {
		return none
	}
	return recipe
}

fn (mut tx Tx) tick_containers() {
	for _, mut c in tx.world.containers {
		if c.slots.len != 3 { continue }
		id := tx.block(c.pos, 0) or { continue }
		was_lit := c.burn > 0
		if was_lit { c.burn-- }
		input, output := c.slots[0], c.slots[2]
		mut cooking := false
		if recipe := c.recipe(input.name) {
			if output.count < 64 && (output.count == 0 || output.name == recipe.output) {
				if c.burn == 0 {
					fuel := c.slots[1]
					if source := item.fuel(fuel.name) {
						if source.residue == '' || fuel.count == 1 {
							c.slots[1] = if source.residue != '' {
								tx.stack(source.residue, 1) or { continue }
							} else {
								fuel.resized(fuel.count - 1)
							}
							c.total = source.burn_ticks
							c.burn = c.total
							c.revision++
						}
					}
				}
				if c.burn > 0 {
					cooking = true
					c.cook++
					duration := if c.kind == 'furnace' { 200 } else { 100 }
					if c.cook >= duration {
						c.slots[2] = tx.stack(recipe.output, output.count + 1) or { continue }
						c.slots[0] = input.resized(input.count - 1)
						c.xp += recipe.experience
						c.cook = 0
						c.revision++
					}
				}
			}
		}
		if !cooking { c.cook = 0 }
		if was_lit != (c.burn > 0) {
			prefix := if c.burn > 0 { 'lit_' } else { '' }
			state := block.State{
				name:       'minecraft:${prefix}${c.kind}'
				properties: tx.world.blocks.state(id).properties
			}
			if next := tx.world.blocks.id(state) {
				tx.set_block(c.pos, 0, next) or { continue }
			}
		}
	}
}
