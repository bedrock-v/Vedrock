module world

import server.world.block

enum RedstoneKind {
	wire
	torch
	lever
	button
	plate
	daylight
	observer
	repeater
	comparator
	lamp
	source
}

// Face points into the support for attached switches and torches, and out of directional sources.
struct RedstoneDevice {
	block_runtime int
	kind          RedstoneKind
	face          int
	power         int
	delay         int
}

const directions = ['down', 'up', 'north', 'south', 'west', 'east']

fn (s BlockPos) id(tx &Tx) int {
	return int(tx.block(s, 0) or { return -1 })
}

fn property(s block.State, key string) int {
	for p in s.properties {
		if p.name != key { continue }
		v := p.value
		return match v {
			string { directions.index(v) }
			i32 { int(v) }
			u8 { int(v) }
		}
	}
	return 0
}

fn with_signal(id int, key string, signal int) ?int {
	reg := block.vanilla()
	s := reg.state(u32(id))
	mut props := s.properties.clone()
	for i, p in props {
		if p.name != key { continue }
		value := if p.value is u8 { block.Value(u8(signal)) } else { block.Value(i32(signal)) }
		props[i] = block.Property{key, value}
		return int(reg.id(block.State{s.name, props})?)
	}
	return none
}

fn renamed_id(id int, name string) ?int {
	reg := block.vanilla()
	return int(reg.id(block.State{name, reg.state(u32(id)).properties})?)
}

fn device(id int) ?RedstoneDevice {
	if id < 0 { return none }
	s := block.vanilla().state(u32(id))
	name := s.name.trim_string_left('minecraft:')
	mut kind := RedstoneKind.source
	mut power := 0
	mut delay := 0
	mut face := 0
	match name {
		'redstone_block' { power = 15 }
		'redstone_wire' {
			kind = .wire
			power = property(s, 'redstone_signal')
			delay = 1
		}
		'redstone_lamp', 'lit_redstone_lamp' {
			kind = .lamp
			power = if name.starts_with('lit') { 15 } else { 0 }
			delay = 1
		}
		'redstone_torch', 'unlit_redstone_torch' {
			kind = .torch
			power = if name.starts_with('unlit') { 0 } else { 15 }
			f := property(s, 'torch_facing_direction')
			face = if f < 2 { 0 } else { f ^ 1 }
			delay = 2
		}
		'lever' {
			kind = .lever
			power = 15 * property(s, 'open_bit')
			face = property(s, 'lever_direction') ^ 1
		}
		'powered_repeater', 'unpowered_repeater' {
			kind = .repeater
			power = if name.starts_with('powered') { 15 } else { 0 }
			face = property(s, 'minecraft:cardinal_direction') ^ 1
			delay = 2 * (1 + property(s, 'repeater_delay'))
		}
		'daylight_detector', 'daylight_detector_inverted' {
			kind = .daylight
			power = property(s, 'redstone_signal')
		}
		else {
			if name.ends_with('_button') {
				kind = .button
				power = 15 * property(s, 'button_pressed_bit')
				face = property(s, 'facing_direction') ^ 1
				if power > 0 { delay = if name == 'stone_button' { 20 } else { 30 } }
			} else if name.ends_with('_pressure_plate') {
				kind = .plate
				power = property(s, 'redstone_signal')
			} else {
				return none
			}
		}
	}
	return RedstoneDevice{ block_runtime: id, kind: kind, face: face, power: power, delay: delay }
}

fn conducts(id int) bool {
	if id < 0 { return false }
	name := block.vanilla().state(u32(id)).name
	return name.ends_with('_planks') || name.ends_with('_log') || name.ends_with('_wool') || name.ends_with('_bricks') || name in [
		'minecraft:stone',
		'minecraft:cobblestone',
		'minecraft:dirt',
		'minecraft:grass_block',
		'minecraft:iron_block',
		'minecraft:gold_block',
		'minecraft:redstone_lamp',
		'minecraft:lit_redstone_lamp',
	]
}

fn (p BlockPos) side(face int) BlockPos {
	return match face {
		0 { BlockPos{p.x, p.y - 1, p.z} }
		1 { BlockPos{p.x, p.y + 1, p.z} }
		2 { BlockPos{p.x, p.y, p.z - 1} }
		3 { BlockPos{p.x, p.y, p.z + 1} }
		4 { BlockPos{p.x - 1, p.y, p.z} }
		else { BlockPos{p.x + 1, p.y, p.z} }
	}
}

fn (d RedstoneDevice) output(w &Tx, p BlockPos, face int, strong bool) int {
	if d.power == 0 {
		return 0
	}
	match d.kind {
		.source, .daylight { return if strong { 0 } else { d.power } }
		.lever, .button, .plate { return if !strong || face == d.face { d.power } else { 0 } }
		.torch { return if face != d.face && (!strong || face == 1) { d.power } else { 0 } }
		.observer, .repeater, .comparator {
			if face != d.face {
				return 0
			}
			return d.power
		}
		.wire {
			if strong || face == 1 || (face >= 2 && !wire_points_at(w, p, face)) {
				return 0
			}
			return d.power
		}
		.lamp { return 0 }
	}
}

// A weakly powered block can run a consumer, but cannot feed dust back into itself.
fn conducted_power(w &Tx, p BlockPos, strong_only bool) int {
	mut power := 0
	for face in 0 .. 6 {
		side := p.side(face)
		d := device(side.id(w)) or { continue }
		level := d.output(w, side, face ^ 1, strong_only || d.kind != .wire)
		if level > power {
			power = level
		}
	}
	return power
}

fn input_from(w &Tx, p BlockPos, face int, dust bool) int {
	side := p.side(face)
	id := side.id(w)
	if d := device(id) {
		if d.kind == .wire && dust {
			return 0
		}
		if d.kind != .lamp {
			return d.output(w, side, face ^ 1, false)
		}
	}
	return if conducts(id) { conducted_power(w, side, dust) } else { 0 }
}

// redstone_power returns the strongest input at the receiving block, from 0 to 15.
pub fn redstone_power(w &Tx, x int, y int, z int) int {
	p := BlockPos{x, y, z}
	mut power := 0
	for face in 0 .. 6 {
		level := input_from(w, p, face, false)
		if level > power {
			power = level
		}
	}
	return power
}

pub fn is_powered(w &Tx, x int, y int, z int) bool {
	return redstone_power(w, x, y, z) > 0
}

fn wire_neighbor(w &Tx, p BlockPos, face int) ?RedstoneDevice {
	side := p.side(face)
	id := side.id(w)
	if d := device(id) {
		if d.kind in [.repeater, .comparator] && d.face / 2 != face / 2 {
			return none
		}
		if d.kind != .lamp {
			return d
		}
	}
	if conducts(id) && conducts(p.side(1).id(w)) {
		return none
	}
	step := side.side(if conducts(id) { 1 } else { 0 })
	d := device(step.id(w)) or { return none }
	if d.kind == .wire {
		return d
	}
	return none
}

fn wire_points_at(w &Tx, p BlockPos, face int) bool {
	mut count := 0
	mut last := 0
	for f in 2 .. 6 {
		if wire_neighbor(w, p, f) != none {
			if f == face {
				return true
			}
			count++
			last = f
		}
	}
	return count == 0 || (count == 1 && last == (face ^ 1))
}

fn wire_power(w &Tx, p BlockPos) int {
	mut power := 0
	for face in 0 .. 6 {
		level := input_from(w, p, face, true)
		if level > power {
			power = level
		}
		if face >= 2 {
			if d := wire_neighbor(w, p, face) {
				if d.kind == .wire && d.power - 1 > power {
					power = d.power - 1
				}
			}
		}
	}
	return power
}
