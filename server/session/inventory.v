module session

import bedrock_v.protocol.packets
import bedrock_v.protocol.types
import server.item
import server.network
import server.world

const armor_start = 37
const window_start = 41

pub fn (mut pl Player) receive(stack item.Stack) ! {
	if pl.replies.len >= 64 { return error('Inventory busy') }
	for i in 0 .. 36 {
		if pl.inventory[i].count == 0 {
			pl.inventory[i] = stack
			pl.sync_inventory()
			return
		}
	}
	return error('Inventory full')
}

fn slot(info types.ItemStackRequestSlotInfo, size int) !int {
	n := int(info.slot)
	match info.container_name.container {
		.inventory_container, .combined_hotbar_and_inventory_container, .hotbar_container {
			if n >= 0 && n < 36 { return n }
		}
		.cursor_container { return 36 }
		.armor_container {
			if n >= 0 && n < 4 { return armor_start + n }
		}
		.enchanting_input_container {
			if size == 2 { return window_start }
		}
		.enchanting_material_container {
			if size == 2 { return window_start + 1 }
		}
		.dynamic_container {
			if (info.container_name.dynamic_id or { -1 }) == 1 && n >= 0 && n < size {
				return window_start + n
			}
		}
		.furnace_ingredient_container, .smoker_ingredient_container,
		.blast_furnace_ingredient_container {
			if size == 3 { return window_start }
		}
		.furnace_fuel_container {
			if size == 3 { return window_start + 1 }
		}
		.furnace_result_container {
			if size == 3 { return window_start + 2 }
		}
		else {}
	}
	return error('Invalid slot')
}

fn (mut pl Player) request(mut tx world.Tx, id i32, actions []types.ItemStackRequestActionType) {
	mut response := types.ItemStackResponseInfo{ client_request_id: id }
	changes := pl.transfer(mut tx, actions) or {
		response.result = .error
		[]types.ItemStackResponseContainerInfo{}
	}
	if changes.len > 0 {
		response.has_containers = true
		response.containers = changes
	}
	pl.replies << &packets.ItemStackResponsePacket{ responses: [response] }
	pl.sync_inventory()
	pl.window_revision = max_u64
	pl.sync_window(mut tx)
}

fn (mut pl Player) transfer(mut tx world.Tx, actions []types.ItemStackRequestActionType) ![]types.ItemStackResponseContainerInfo {
	if actions.len == 0 || actions.len > 64 { return error('Invalid action count') }
	mut stacks := pl.inventory.clone()
	mut container := &world.Container{}
	if pos := pl.window {
		if !pl.near(pos) { return error('Too far away') }
		container = pl.container(mut tx, pos) or { return error('Missing container') }
		stacks << container.slots
	}
	size := container.slots.len
	if size == 2 {
		first := actions[0]
		if first is types.ItemStackActionCraftRecipe {
			return pl.enchant_item(mut tx, first.recipe_network_id)!
		}
	}
	mut touched := map[int]types.ItemStackRequestSlotInfo{}
	mut creative := ?item.Stack(none)
	for action in actions {
		mut src := types.ItemStackRequestSlotInfo{}
		mut dst := types.ItemStackRequestSlotInfo{}
		mut amount := 0
		mut swap := false
		match action {
			types.ItemStackActionCraftCreative {
				if pl.game_type != .creative { return error('Creative mode required') }
				creative = network.creative_stack(action.creative_item_network_id) or { return error('Invalid creative item') }
				continue
			}
			types.ItemStackActionDestroy {
				if pl.game_type != .creative { return error('Creative mode required') }
				index := slot(action.source, size)!
				old := stacks[index]
				if index >= window_start || action.amount <= 0 || old.count < action.amount || old.id != action.source.raw_id {
					return error('Invalid discard')
				}
				stacks[index] = old.resized(old.count - action.amount)
				touched[index] = action.source
				continue
			}
			types.ItemStackActionTake, types.ItemStackActionPlace {
				src = action.source
				dst = action.destination
				amount = action.amount
			}
			types.ItemStackActionSwap {
				src = action.source
				dst = action.destination
				swap = true
			}
			else { return error('Unsupported action') }
		}
		if src.container_name.container == .created_output_container {
			entry := creative or { return error('Missing creative request') }
			b := slot(dst, size)!
			if swap || amount < 1 || stacks[b].count != 0 || (size == 3 && b == window_start + 2) {
				return error('Invalid creative destination')
			}
			stack := tx.stack(entry.name, amount)!
			stacks[b] = item.Stack{ ...stack, block_hash: entry.block_hash }
			creative = none
			touched[b] = dst
			continue
		}
		a, b := slot(src, size)!, slot(dst, size)!
		from, to := stacks[a], stacks[b]
		if a == b || (a !in touched && src.raw_id != from.id) || (b !in touched && dst.raw_id != to.id) {
			return error('Stale slot')
		}
		if size == 3 && (b == window_start + 2 || (swap && a == window_start + 2 && to.count != 0)) {
			return error('Cannot insert into furnace output')
		}
		if swap {
			stacks[a], stacks[b] = to, from
		} else {
			if amount < 1 || amount > from.count || to.count + amount > item.stack_limit(from.name) || (to.count > 0 && (from.name != to.name || from.enchants.len > 0 || to.enchants.len > 0)) {
				return error('Invalid transfer')
			}
			stacks[a] = from.resized(from.count - amount)
			stacks[b] = if to.count > 0 {
				to.resized(to.count + amount)
			} else if amount == from.count {
				from
			} else {
				split := tx.stack(from.name, amount)!
				item.Stack{ ...from, id: split.id, count: amount }
			}
		}
		touched[a] = src
		touched[b] = dst
	}
	for i in armor_start .. window_start {
		if stacks[i].count == 0 { continue }
		piece := item.armor(stacks[i].name) or { return error('Invalid armor') }
		if int(piece.slot) != i - armor_start || stacks[i].count != 1 {
			return error('Invalid armor slot')
		}
	}
	if size == 2 {
		input, lapis := stacks[window_start], stacks[window_start + 1]
		if input.count > 1 || (lapis.count > 0 && lapis.name != 'minecraft:lapis_lazuli') {
			return error('Invalid enchanting slots')
		}
	}
	if size == 3 {
		input, fuel := stacks[window_start], stacks[window_start + 1]
		if input.count > 0 {
			container.recipe(input.name) or { return error('Invalid ingredient') }
		}
		if fuel.count > 0 && fuel.name != container.slots[1].name {
			item.fuel(fuel.name) or { return error('Invalid fuel') }
		}
		if input.name != container.slots[0].name { container.cook = 0 }
		if stacks[window_start + 2].count < container.slots[2].count {
			pl.award(container.xp)
			container.xp = 0
		}
	}
	if size > 0 {
		if container.kind.ends_with('shulker_box') && stacks[window_start..].any(it.name.ends_with('shulker_box')) {
			return error('Nested shulker boxes are not allowed')
		}
		container.slots = stacks[window_start..].clone()
		container.revision++
	}
	pl.inventory = stacks[..window_start].clone()
	mut changes := []types.ItemStackResponseContainerInfo{}
	for index, info in touched {
		stack := stacks[index]
		changes << types.ItemStackResponseContainerInfo{
			container_name: info.container_name
			slots:          [types.ItemStackResponseSlotInfo{
				requested_slot:    info.slot
				slot:              info.slot
				amount:            i8(stack.count)
				item_stack_net_id: stack.id
			}]
		}
	}
	return changes
}
