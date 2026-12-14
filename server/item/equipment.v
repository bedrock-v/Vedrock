module item

const armor_by_name = build_armor()

fn build_armor() map[string]ArmorItem {
	mut result := map[string]ArmorItem{}
	for tier in [ArmorTier.leather, .gold, .copper, .iron, .diamond, .netherite, .chainmail, .turtle] {
		for slot in [ArmorSlot.helmet, .chestplate, .leggings, .boots] {
			if tier == .turtle && slot != .helmet { continue }
			piece := new_armor_item(tier, slot)
			result[piece.id] = piece
		}
	}
	return result
}

pub fn armor(name string) ?ArmorItem {
	return armor_by_name[name] or { return none }
}

pub fn durability(name string) int {
	if name.ends_with('_pickaxe') {
		_, _, limit := pickaxe(name)
		return limit
	}
	if piece := armor(name) { return piece.max_durability }
	return match name {
		'minecraft:shears' { 238 }
		'minecraft:fishing_rod' { 384 }
		'minecraft:carrot_on_a_stick' { 25 }
		'minecraft:warped_fungus_on_a_stick' { 100 }
		'minecraft:elytra' { 432 }
		'minecraft:brush', 'minecraft:flint_and_steel' { 64 }
		else { 0 }
	}
}

pub fn stack_limit(name string) int {
	if name.ends_with('shulker_box') { return 1 }
	if durability(name) > 0 || name.ends_with('_boat') || name.ends_with('_minecart') || name in [
		'minecraft:minecart',
		'minecraft:lava_bucket',
		'minecraft:enchanted_book',
		'minecraft:shield',
	] {
		return 1
	}
	if name == 'minecraft:snowball' { return 16 }
	return 64
}

pub fn (s Stack) wear(amount int) Stack {
	limit := durability(s.name)
	if limit <= 0 { return s }
	if s.damage + amount >= limit { return Stack{} }
	return Stack{ ...s, damage: s.damage + amount }
}
