module session

import rand
import math
import bedrock_v.protocol.enums
import server.world
import server.world.block
import server.item
import server.enchant

fn (mut pl Player) mine_action(tx &world.Tx, action enums.PlayerActionType, pos world.BlockPos) {
	if action == .abort_destroy_block {
		pl.mining_since = -1
	} else if action == .start_destroy_block && pl.game_type == .survival && pl.near(pos) {
		pl.mining_since = tx.current_tick()
		pl.mining_pos = pos
	}
}

fn (mut pl Player) mine(mut tx world.Tx, pos world.BlockPos, name string, slot int) {
	if pl.mining_since < 0 || pl.mining_pos != pos { return }
	spec := item.mining[name] or { return }
	tool := pl.inventory[slot]
	tier, speed, _ := item.pickaxe(tool.name)
	harvest := tier >= spec.tier
	rate := if spec.tier > 0 { speed } else { 1 }
	ticks := int(math.ceil(spec.hardness * (if harvest { 30 } else { 100 }) / rate))
	if tx.current_tick() - pl.mining_since < ticks { return }
	pl.mining_since = -1
	tx.set_block(pos, 0, block.vanilla().air) or { return }
	pl.record(.block_broken, name)
	if tier > 0 && spec.hardness > 0 {
		pl.inventory[slot] = tool.wear(1)
		pl.sync_inventory()
	}
	if !harvest || !tx.game_rules().do_tile_drops { return }
	point := [f32(pos.x) + 0.5, f32(pos.y) + 0.5, f32(pos.z) + 0.5]!
	mut loot := item.BlockLoot{ item_name: name }
	if !tool.enchants.any(it.eid == enchant.id_silk_touch) {
		loot = item.loot_for_block(name) or { loot }
		if xp := item.experience_for_block(name) {
			tx.drop_experience(point, rand.int_in_range(xp.min_amount, xp.max_amount + 1) or { xp.min_amount })
		}
	}
	if loot.item_name == '' { return }
	count := rand.int_in_range(loot.min_count, loot.max_count + 1) or { loot.min_count }
	tx.drop_stack(point, tx.stack(loot.item_name, count) or { return })
}
