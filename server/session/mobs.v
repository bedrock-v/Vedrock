module session

import math
import bedrock_v.protocol.enums
import bedrock_v.protocol.packets
import bedrock_v.protocol.types
import server.world
import server.item
import server.enchant
import server.entity
import server.advancement

pub fn (pl &Player) location() [3]f32 { return pl.position }

pub fn (mut pl Player) collect(stack item.Stack, points int) bool {
	if pl.game_type == .spectator { return false }
	if stack.count > 0 { pl.receive(stack) or { return false } }
	if points > 0 { pl.award(f32(points)) }
	return true
}

fn (mut pl Player) sync_mobs(tx &world.Tx, radius int) {
	mut visible := map[u64][3]f32{}
	for e in tx.entities() {
		if e is world.Mob {
			id := e.id()
			if world.distance_sq(e.position, pl.position) > radius * radius * 256 { continue }
			visible[id] = e.position
			if old := pl.visible[id] {
				if old == e.position { continue }
				pl.replies << &packets.MoveActorAbsolutePacket{
					move_data: types.MoveActorAbsoluteData{
						actor_runtime_id: types.ActorRuntimeID{ value: id }
						position_x:       e.position[0]
						position_y:       e.position[1]
						position_z:       e.position[2]
					}
				}
			} else if e.kind.name == 'item' {
				d := descriptor(e.drop)
				pl.replies << &packets.AddItemActorPacket{
					target_actor_id:   types.ActorUniqueID{ value: i64(id) }
					target_runtime_id: types.ActorRuntimeID{ value: id }
					position:          e.position
					item:              types.NetworkItemStackDescriptor{
						id:               d.id
						stack_size:       d.stack_size
						block_runtime_id: d.block_runtime_id
						user_data_buffer: d.user_data_buffer
						blocking:         d.blocking
					}
				}
			} else {
				pl.replies << &packets.AddActorPacket{
					target_actor_id:   types.ActorUniqueID{ value: i64(id) }
					target_runtime_id: types.ActorRuntimeID{ value: id }
					actor_type:        'minecraft:' + e.kind.name
					position:          e.position
				}
			}
		}
	}
	for id, _ in pl.visible {
		if id !in visible {
			pl.replies << &packets.RemoveActorPacket{ target_actor_id: types.ActorUniqueID{ value: i64(id) } }
		}
	}
	pl.visible = visible
}

fn (mut pl Player) record(trigger advancement.Trigger, name string) {
	for entry in pl.advancements.record(trigger, name) {
		if entry.reward_experience > 0 { pl.award(f32(entry.reward_experience)) }
		pl.replies << &packets.ToastRequestPacket{ title: entry.title, content: entry.description }
	}
}

fn (mut pl Player) interact_mob(mut tx world.Tx, data types.UseItemOnEntityTransactionData) {
	if pl.game_type == .spectator || data.slot < 0 || data.slot >= 9 || data.target_runtime_id !in pl.visible {
		return
	}
	mut mob := tx.mob(data.target_runtime_id) or { return }
	if mob.kind.name in ['item', 'xp_orb', 'snowball', 'tnt', 'lightning_bolt'] { return }
	reach := if pl.game_type == .creative { 36 } else { 16 }
	if world.distance_sq(pl.position, mob.position) > reach { return }
	stack := pl.inventory[data.slot]
	if data.action_type == .attack {
		if tx.current_tick() - pl.last_hit < 10 { return }
		pl.last_hit = tx.current_tick()
		mob.health -= 1 + enchant.attack_bonus(stack.enchants)
		if mob.health <= 0 {
			tx.remove(mob.id()) or { return }
			if mob.kind.category == .monster {
				pl.record(.mob_killed, 'minecraft:' + mob.kind.name)
			}
			if pl.game_type != .creative && tx.game_rules().do_mob_loot {
				if mob.kind.category != .utility {
					tx.drop_experience(mob.position, if mob.kind.category == .monster {
						5
					} else {
						1
					})
				}
				drop := match mob.kind.name {
					'cow' { 'beef' }
					'pig' { 'porkchop' }
					'sheep' { 'mutton' }
					'chicken' { 'chicken' }
					'zombie' { 'rotten_flesh' }
					'skeleton' { 'bone' }
					'spider' { 'string' }
					else { return }
				}
				mut count := 1
				for applied in stack.enchants {
					if applied.eid == enchant.id_looting { count += int(applied.level) }
				}
				tx.drop_stack(mob.position, tx.stack('minecraft:' + drop, count) or { return })
			}
		}
		return
	}
	if mob.kind.name in ['boat', 'minecart'] {
		if pl.riding == 0 && mob.rider == 0 {
			mob.rider = pl.id_
			pl.riding = mob.id()
			pl.link(.riding)
		}
		return
	}
	if mob.offers.len > 0 {
		pl.trade(mut tx, mut mob, stack.name)
		return
	}
	if mob.kind.name == 'wolf' && mob.owner == 0 && stack.name == 'minecraft:bone' {
		mob.owner = pl.id_
	} else {
		food := match mob.kind.name {
			'cow', 'sheep' { 'wheat' }
			'pig', 'rabbit' { 'carrot' }
			'chicken' { 'wheat_seeds' }
			else { return }
		}
		if stack.name != 'minecraft:' + food || mob.cooldown > tx.current_tick() || mob.breed_until > tx.current_tick() {
			return
		}
		mob.breed_until = tx.current_tick() + 600
		for e in tx.entities() {
			if e is world.Mob && e.kind.name == mob.kind.name && e.id() != mob.id() && e.breed_until > tx.current_tick() && world.distance_sq(e.position, mob.position) < 16 {
				mut mate := tx.mob(e.id()) or { continue }
				mut child := tx.summon(mob.kind.name, world.at(mob.position)) or { break }
				child.cooldown = tx.current_tick() + 24000
				mob.cooldown = tx.current_tick() + 6000
				mate.cooldown = mob.cooldown
				mob.breed_until = 0
				mate.breed_until = 0
				break
			}
		}
	}
	if pl.game_type != .creative {
		pl.inventory[data.slot] = stack.resized(stack.count - 1)
		pl.sync_inventory()
	}
}

fn pay(mut slots []item.Stack, cost entity.TradeItem) bool {
	mut left := cost.count
	for i in 0 .. 36 {
		if left <= 0 { break }
		if slots[i].name != cost.name { continue }
		take := math.min(left, slots[i].count)
		slots[i] = slots[i].resized(slots[i].count - take)
		left -= take
	}
	return left == 0
}

fn (mut pl Player) trade(mut tx world.Tx, mut m world.Mob, held string) {
	for i, offer in m.offers {
		if offer.disabled() || offer.buy_a.name != held { continue }
		mut slots := pl.inventory.clone()
		if !pay(mut slots, entity.TradeItem{held, offer.price()}) || !pay(mut slots, offer.buy_b) {
			continue
		}
		for j in 0 .. 36 {
			if slots[j].count > 0 { continue }
			slots[j] = tx.stack(offer.sell.name, offer.sell.count) or { return }
			pl.inventory = slots
			m.offers[i].uses++
			pl.sync_inventory()
			return
		}
	}
}

fn (mut pl Player) link(kind enums.ActorLinkType) {
	pl.replies << &packets.SetActorLinkPacket{
		link: types.ActorLink{
			actor_unique_id_a:   types.ActorUniqueID{ value: i64(pl.riding) }
			actor_unique_id_b:   types.ActorUniqueID{ value: i64(pl.id_) }
			link_type:           kind
			passenger_initiated: true
		}
	}
}

fn (mut pl Player) dismount(mut tx world.Tx) {
	if pl.riding == 0 { return }
	if mut m := tx.mob(pl.riding) {
		if m.rider == pl.id_ { m.rider = 0 }
	}
	pl.link(.@none)
	pl.riding = 0
	pl.correct_position(tx.current_tick())
}

fn (mut pl Player) steer(mut tx world.Tx, p &packets.PlayerAuthInputPacket) bool {
	mut m := tx.mob(pl.riding) or {
		pl.dismount(mut tx)
		return false
	}
	if m.rider != pl.id_ {
		pl.dismount(mut tx)
		return false
	}
	if m.cooldown > tx.current_tick() { return true }
	m.cooldown = tx.current_tick() + 1
	yaw := f64(finite_or(p.player_rotation[1], 0)) * math.pi / 180
	speed := f32(m.kind.speed * math.clamp(finite_or(p.move_vector[1], 0), f32(-1), f32(1)))
	next := [m.position[0] - f32(math.sin(yaw)) * speed, m.position[1],
		m.position[2] + f32(math.cos(yaw)) * speed]!
	if tx.vehicle_path(m.kind.name, world.at(next)) { m.position = next }
	pl.position = m.position
	return true
}
