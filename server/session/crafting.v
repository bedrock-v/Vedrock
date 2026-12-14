module session

import server.command
import server.world
import server.item

fn (mut pl Player) run_command(mut tx world.Tx, raw string) !string {
	args := raw.trim_space().trim_string_left('/').to_lower().fields()
	if args.len == 0 || args[0] != 'craft' {
		return command.execute(mut tx, raw, pl.operator)
	}
	if args.len != 2 || pl.game_type == .spectator { return error('Usage: craft item') }
	name := args[1].trim_string_left('minecraft:')
	material := match name {
		'crafting_table', 'wooden_pickaxe' { 'planks' }
		'stone_pickaxe' { 'minecraft:cobblestone' }
		'iron_pickaxe' { 'minecraft:iron_ingot' }
		else { return error('Unknown recipe') }
	}
	mut slots := pl.inventory.clone()
	if name == 'crafting_table' {
		take_ingredient(mut slots, material, 4)!
	} else {
		take_ingredient(mut slots, material, 3)!
		take_ingredient(mut slots, 'minecraft:stick', 2)!
	}
	for i in 0 .. 36 {
		if slots[i].count != 0 { continue }
		result := tx.stack('minecraft:' + name, 1)!
		slots[i] = result
		pl.inventory = slots
		pl.sync_inventory()
		pl.record(.item_crafted, result.name)
		return 'Crafted ' + name
	}
	return error('Inventory full')
}

fn take_ingredient(mut slots []item.Stack, name string, amount int) ! {
	mut left := amount
	for i in 0 .. 36 {
		s := slots[i]
		if s.name != name && !(name == 'planks' && s.name.ends_with('_planks')) { continue }
		taken := if s.count < left { s.count } else { left }
		slots[i] = s.resized(s.count - taken)
		left -= taken
		if left == 0 { return }
	}
	return error('Missing ' + name)
}
