module session

import math
import server.item
import server.enchant
import server.world
import bedrock_v.protocol.packets
import bedrock_v.protocol.types

fn (mut pl Player) sync_armor() {
	mut points := 0
	for stack in pl.inventory[armor_start..window_start] {
		if piece := item.armor(stack.name) { points += piece.defense }
	}
	pl.replies << &packets.InventoryContentPacket{
		inventory_id:        120
		slots:               pl.inventory[armor_start..window_start].map(descriptor(it))
		container_name_data: types.FullContainerName{ container: .armor_container }
	}
	pl.replies << &packets.UpdateAttributesPacket{
		target_runtime_id: types.ActorRuntimeID{ value: pl.id_ }
		attribute_list:    [
			packets.AttributeData{ attribute_name: 'minecraft:armor', max_value: 20, default_max: 20, current_value: f32(points) },
			packets.AttributeData{ attribute_name: 'minecraft:health', max_value: 20, default_max: 20, default_value: 20, current_value: pl.health },
		]
	}
}

pub fn (mut pl Player) hurt(mut tx world.Tx, amount f32, cause string) {
	if pl.game_type !in [.survival, .adventure] || tx.current_tick() < pl.hurt_until || amount <= 0 {
		return
	}
	pl.hurt_until = tx.current_tick() + 10
	bypass := cause in ['void', 'starvation', 'drowning', 'fall', 'suffocation', 'magic', 'poison',
		'wither', 'fire_tick']
	mut defense, mut toughness, mut factor := f32(0), f32(0), f32(0)
	for i in armor_start .. window_start {
		stack := pl.inventory[i]
		piece := item.armor(stack.name) or { continue }
		if cause in ['void', 'starvation'] { continue }
		for applied in stack.enchants {
			if applied.eid == enchant.id_protection || (cause == 'fire' && applied.eid == enchant.id_fire_protection) || (cause == 'blast' && applied.eid == enchant.id_blast_protection) {
				factor += enchant.protection_factor([applied])
			}
		}
		if bypass { continue }
		defense += piece.defense
		toughness += piece.toughness
		pl.inventory[i] = stack.wear(math.max(1, int(amount / 4)))
		if pl.inventory[i].count == 0 {
			pl.replies << &packets.PlaySoundPacket{
				name:     'random.break'
				position: types.NetworkBlockPosition{ x: int(pl.position[0] * 8), y: int(pl.position[1] * 8), z: int(pl.position[2] * 8) }
				volume:   1
				pitch:    1
			}
		}
	}
	effective := math.min(f32(20), math.max(defense / 5, defense - amount / (2 + toughness / 4)))
	pl.health -= amount * (1 - effective / 25) * (1 - math.min(f32(20), factor) / 25)
	if pl.health <= 0 {
		spawn_pos := tx.spawn()
		pl.dismount(mut tx)
		pl.close_window(true)
		if !tx.game_rules().keep_inventory {
			for i in 0 .. window_start {
				if pl.inventory[i].count > 0 && tx.drop_stack(pl.position, pl.inventory[i]) {
					pl.inventory[i] = item.Stack{}
				}
			}
			tx.drop_experience(pl.position, math.min(100, pl.level * 7))
			pl.level = 0
			pl.experience = 0
			pl.send_experience()
			pl.sync_inventory()
		}
		pl.position = [f32(spawn_pos.x) + 0.5, f32(spawn_pos.y), f32(spawn_pos.z) + 0.5]!
		pl.health = 20
		pl.correct_position(tx.current_tick())
	}
	pl.sync_armor()
}
