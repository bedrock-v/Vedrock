module world

import server.item

pub fn (mut tx Tx) drop_stack(pos [3]f32, stack item.Stack) bool {
	if stack.count == 0 { return false }
	mut m := tx.summon('item', at(pos)) or { return false }
	m.drop = stack
	m.position = pos
	return true
}

pub fn (mut tx Tx) drop_experience(pos [3]f32, points int) {
	if points <= 0 { return }
	for mut e in tx.entities() {
		if mut e is Mob && e.kind.name == 'xp_orb' && distance_sq(pos, e.position) <= 1 && e.points + points <= 32767 {
			e.points += points
			e.age = 0
			return
		}
	}
	mut orb := tx.summon('xp_orb', at(pos)) or { return }
	orb.points = points
	orb.position = pos
}

fn (mut m Mob) tick_pickup(mut tx Tx) {
	if m.age >= 6000 {
		tx.remove(m.id_) or {}
		return
	}
	if m.age < 10 { return }
	mut nearest := f32(64)
	mut target := m.position
	for _, h in tx.world.entities {
		mut e := h.entity
		if mut e is Visitor {
			d := distance_sq(m.position, e.location())
			if d <= 2.25 {
				if e.collect(m.drop, m.points) {
					tx.remove(m.id_) or {}
					return
				}
			} else if m.points > 0 && d < nearest {
				target = e.location()
				nearest = d
			}
		}
	}
	for i in 0 .. 3 { m.position[i] += (target[i] - m.position[i]) * 0.1 }
}
