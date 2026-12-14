module world

import math
import rand
import server.entity
import server.item

pub interface Visitor {
	Entity
	location() [3]f32
mut:
	hurt(mut tx Tx, amount f32, cause string)
	collect(stack item.Stack, points int) bool
}

pub struct Mob {
	id_ u64
pub:
	kind entity.Kind
pub mut:
	position    [3]f32
	velocity    [3]f32
	health      f32
	rider       u64
	owner       u64
	natural     bool
	breed_until i64
	cooldown    i64
	offers      []entity.TradeOffer
	age         int
	drop        item.Stack
	points      int
}

pub fn (m &Mob) id() u64 { return m.id_ }

pub fn (tx &Tx) mob(id u64) ?&Mob {
	h := tx.world.entities[id] or { return none }
	return ref[Mob](h).get(tx)
}

pub fn (mut tx Tx) summon(name string, pos BlockPos) !&Mob {
	kind := entity.kind(name) or { return error('Unknown entity') }
	tx.block(pos, 0) or { return error('Position is not loaded') }
	if tx.count() >= 4096 { return error('Entity limit reached') }
	tx.world.next_mob++
	mut m := &Mob{
		id_:      tx.world.next_mob
		kind:     kind
		health:   kind.health
		position: [f32(pos.x) + 0.5, f32(pos.y), f32(pos.z) + 0.5]!
	}
	if kind.name == 'villager_v2' {
		mut job := entity.Profession.farmer
		for face in 2 .. 6 {
			id := tx.block(pos.side(face), 0) or { continue }
			job = entity.profession_for_workstation(tx.world.blocks.state(id).name) or { continue }
			break
		}
		m.offers = entity.offers_for_level(job, 1)
	} else if kind.name == 'wandering_trader' {
		m.offers = entity.wandering_trader_offers()
	}
	tx.add(new_handle(m.id_, m))
	return m
}

pub fn at(pos [3]f32) BlockPos {
	return BlockPos{int(math.floor(pos[0])), int(math.floor(pos[1])), int(math.floor(pos[2]))}
}

pub fn distance_sq(a [3]f32, b [3]f32) f32 {
	x, y, z := a[0] - b[0], a[1] - b[1], a[2] - b[2]
	return x * x + y * y + z * z
}

pub fn (tx &Tx) vehicle_path(name string, pos BlockPos) bool {
	id := tx.block(pos, 0) or { return false }
	state := tx.world.blocks.state(id).name
	if name == 'minecart' { return state.ends_with('rail') }
	return id == tx.world.blocks.air || state.ends_with('water')
}

fn (tx &Tx) walkable(pos BlockPos) bool {
	air := tx.world.blocks.air
	return (tx.block(pos, 0) or { return false }) == air && (tx.block(pos.side(1), 0) or { return false }) == air && (tx.block(pos.side(0), 0) or { return false }) != air
}

fn (mut m Mob) tick(mut tx Tx, current i64) {
	m.age++
	if m.kind.name == 'lightning_bolt' {
		if m.age == 1 { tx.strike(m.position) }
		if m.age >= 4 { tx.remove(m.id_) or {} }
		return
	}
	if m.kind.name in ['item', 'xp_orb'] {
		m.tick_pickup(mut tx)
		return
	}
	if m.age % 12000 == 0 {
		for mut offer in m.offers { offer.restock() }
	}
	if m.rider != 0 {
		if tx.entity(m.rider) == none { m.rider = 0 }
		return
	}
	if m.kind.name == 'tnt' {
		if m.age >= 80 {
			tx.remove(m.id_) or { return }
			tx.explode(m.position)
		}
		return
	}
	if m.kind.name == 'snowball' {
		m.tick_snowball(mut tx)
		return
	}
	if m.kind.name in ['boat', 'minecart'] { return }
	if current % 20 == 0 {
		mut nearest := f32(1e9)
		mut victim := u64(0)
		mut target := m.position
		for _, h in tx.world.entities {
			v := h.entity
			if v is Visitor {
				d := distance_sq(m.position, v.location())
				if d < nearest && (m.owner == 0 || v.id() == m.owner) {
					nearest = d
					target = v.location()
					victim = v.id()
				}
			}
		}
		if m.natural && nearest > 128 * 128 {
			tx.remove(m.id_) or {}
			return
		}
		if m.kind.movement == .stationary { return }
		if m.kind.category == .monster && nearest <= 3 && victim != 0 {
			mut player := tx.entity(victim) or { return }
			if mut player is Visitor { player.hurt(mut tx, m.kind.damage, 'mob') }
		}
		if (m.kind.category == .monster || m.owner != 0) && nearest < 32 * 32 {
			scale := if nearest > 2 { m.kind.speed / math.sqrtf(nearest) } else { f32(0) }
			m.velocity = [(target[0] - m.position[0]) * scale, f32(0),
				(target[2] - m.position[2]) * scale]!
		} else {
			m.velocity = [(rand.f32() - 0.5) * m.kind.speed, f32(0), (rand.f32() - 0.5) * m.kind.speed]!
		}
	}
	if m.velocity[0] == 0 && m.velocity[2] == 0 { return }
	next := [m.position[0] + m.velocity[0], m.position[1], m.position[2] + m.velocity[2]]!
	if tx.walkable(at(next)) { m.position = next }
}

fn (mut tx Tx) spawn_near_players() {
	mut players := [][3]f32{}
	mut animals, mut monsters := 0, 0
	for _, h in tx.world.entities {
		e := h.entity
		if e is Visitor { players << e.location() }
		if e is Mob && e.natural {
			if e.kind.category == .monster { monsters++ } else { animals++ }
		}
	}
	night := tx.time() % day_length in 13000 .. 23000 || tx.weather() == .thunder
	for center in players {
		hostile := night && monsters < players.len * 8
		if !hostile && animals >= players.len * 4 { continue }
		for _ in 0 .. 4 {
			dx := rand.int_in_range(-44, 45) or { continue }
			dz := rand.int_in_range(-44, 45) or { continue }
			if dx * dx + dz * dz > 44 * 44 || dx * dx + dz * dz < 24 * 24 { continue }
			base := at(center)
			for y := base.y + 16; y >= base.y - 16; y-- {
				p := BlockPos{base.x + dx, y, base.z + dz}
				if !tx.walkable(p) { continue }
				point := [f32(p.x), f32(y), f32(p.z)]!
				if players.any(distance_sq(it, point) < 24 * 24) { break }
				pool := if hostile {
					['zombie', 'skeleton', 'creeper', 'spider']
				} else {
					['pig', 'cow', 'sheep', 'chicken']
				}
				mut m := tx.summon(pool[rand.intn(pool.len) or { 0 }], p) or { break }
				m.natural = true
				if hostile { monsters++ } else { animals++ }
				break
			}
			break
		}
	}
}
