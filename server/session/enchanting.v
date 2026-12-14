module session

import rand
import bedrock_v.protocol.enums
import bedrock_v.protocol.packets
import bedrock_v.protocol.types
import server.enchant
import server.item
import server.world
import server.world.block

fn shelves(tx &world.Tx, pos world.BlockPos) int {
	mut count := 0
	reg := block.vanilla()
	for x in -2 .. 3 {
		for z in -2 .. 3 {
			if x > -2 && x < 2 && z > -2 && z < 2 { continue }
			for y in 0 .. 2 {
				gap := tx.block(world.BlockPos{pos.x + x / 2, pos.y + y, pos.z + z / 2}, 0) or { continue }
				if gap != reg.air { continue }
				id := tx.block(world.BlockPos{pos.x + x, pos.y + y, pos.z + z}, 0) or { continue }
				if reg.state(id).name == 'minecraft:bookshelf' { count++ }
			}
		}
	}
	return count
}

fn (pl &Player) offers(tx &world.Tx, pos world.BlockPos) []enchant.TableOffer {
	stack := pl.table.slots[0]
	if stack.count != 1 || stack.enchants.len > 0 { return []enchant.TableOffer{} }
	return enchant.table_offers(stack.name, pl.enchant_seed, shelves(tx, pos))
}

fn (mut pl Player) send_offers(tx &world.Tx, pos world.BlockPos) {
	if pl.enchant_seed == 0 { pl.enchant_seed = rand.u32() }
	mut options := []packets.OptionsEntry{}
	for index, offer in pl.offers(tx, pos) {
		mut enchants := types.ItemEnchants{ slot: index }
		for e in offer.enchantments {
			enchants.enchants_for_given_activation[1] << types.ItemEnchant{
				enchant_type:  unsafe { enums.EnchantType(e.eid) }
				enchant_level: i8(e.level)
			}
		}
		options << packets.OptionsEntry{ cost: u8(offer.requirement), enchants: enchants, enchant_name: 'arcane', enchant_net_id: u32(index) }
	}
	pl.replies << &packets.PlayerEnchantOptionsPacket{ options: options }
}

fn (mut pl Player) enchant_item(mut tx world.Tx, option u32) ![]types.ItemStackResponseContainerInfo {
	pos := pl.window or { return error('No open window') }
	offers := pl.offers(tx, pos)
	if option >= u32(offers.len) { return error('Unknown offer') }
	offer := offers[option]
	if offer.enchantments.len == 0 { return error('Empty offer') }
	cost := int(option) + 1
	input, lapis := pl.table.slots[0], pl.table.slots[1]
	name := if input.name == 'minecraft:book' { 'minecraft:enchanted_book' } else { input.name }
	result := tx.stack(name, 1)!
	if pl.game_type != .creative {
		if pl.level < offer.requirement || pl.level < cost || lapis.count < cost || lapis.name != 'minecraft:lapis_lazuli' {
			return error('Not enough levels or lapis')
		}
		pl.table.slots[1] = lapis.resized(lapis.count - cost)
		pl.experience *= f32(next_level(pl.level - cost)) / next_level(pl.level)
		pl.level -= cost
		pl.send_experience()
	}
	pl.table.slots[0] = item.Stack{ ...result, enchants: offer.enchantments }
	pl.table.revision++
	pl.enchant_seed = rand.u32()
	return []types.ItemStackResponseContainerInfo{}
}
