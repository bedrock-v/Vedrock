module enchant

fn test_enchantability_by_material() {
	assert enchantability('minecraft:golden_sword')? == 22
	assert enchantability('minecraft:diamond_chestplate')? == 10
	assert enchantability('minecraft:book')? == 1
	assert enchantability('minecraft:dirt') == none
	assert enchantability('minecraft:stick') == none
}

fn test_table_offers_are_seeded() {
	a := table_offers('minecraft:iron_sword', 42, 15)
	b := table_offers('minecraft:iron_sword', 42, 15)
	assert a.len == table_option_count
	assert a == b
}

fn test_table_offers_cost_rises_with_rows() {
	offers := table_offers('minecraft:diamond_pickaxe', 7, 15)
	assert offers.len == table_option_count
	assert offers[2].requirement >= 30
	for offer in offers {
		assert offer.requirement >= 1
		assert offer.enchantments.len > 0
	}
}

fn test_table_offers_only_fit_the_item() {
	for seed in 0 .. 50 {
		for offer in table_offers('minecraft:iron_boots', u32(seed), 15) {
			for applied in offer.enchantments {
				e := get(applied.eid)?
				assert e.can_enchant('minecraft:iron_boots')
				assert applied.level >= e.min_level() && applied.level <= e.max_level()
			}
		}
	}
}

fn test_table_offers_never_conflict() {
	for seed in 0 .. 100 {
		for offer in table_offers('minecraft:golden_sword', u32(seed), 15) {
			for i, a in offer.enchantments {
				for b in offer.enchantments[i + 1..] {
					assert compatible(a.eid, b.eid)
				}
			}
		}
	}
}

fn test_unenchantable_item_has_no_offers() {
	assert table_offers('minecraft:dirt', 1, 15).len == 0
}

fn test_grindstone_helpers() {
	assert is_curse(id_curse_of_vanishing)
	assert !is_curse(id_sharpness)
	assert table_min_cost(id_sharpness, 2) == 12
	assert table_min_cost(id_mending, 1) == 0
}

fn test_compatible_groups() {
	assert !compatible(id_sharpness, id_smite)
	assert !compatible(id_silk_touch, id_fortune)
	assert !compatible(id_riptide, id_channeling)
	assert compatible(id_sharpness, id_unbreaking)
	assert compatible(id_loyalty, id_channeling)
}
