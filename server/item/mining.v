module item

pub struct Mining {
pub:
	hardness f32
	tier     int
}

pub const mining = {
	'minecraft:stone':                              Mining{1.5, 1}
	'minecraft:cobblestone':                        Mining{2, 1}
	'minecraft:dirt':                               Mining{0.5, 0}
	'minecraft:grass_block':                        Mining{0.6, 0}
	'minecraft:coal_ore':                           Mining{3, 1}
	'minecraft:iron_ore':                           Mining{3, 2}
	'minecraft:copper_ore':                         Mining{3, 2}
	'minecraft:lapis_ore':                          Mining{3, 2}
	'minecraft:gold_ore':                           Mining{3, 3}
	'minecraft:diamond_ore':                        Mining{3, 3}
	'minecraft:emerald_ore':                        Mining{3, 3}
	'minecraft:redstone_ore':                       Mining{3, 3}
	'minecraft:stone_bricks':                       Mining{1.5, 1}
	'minecraft:mossy_stone_bricks':                 Mining{1.5, 1}
	'minecraft:cracked_stone_bricks':               Mining{1.5, 1}
	'minecraft:chiseled_stone_bricks':              Mining{1.5, 1}
	'minecraft:smooth_stone':                       Mining{2.0, 1}
	'minecraft:brick_block':                        Mining{2.0, 1}
	'minecraft:mud_bricks':                         Mining{1.5, 1}
	'minecraft:deepslate':                          Mining{3.0, 1}
	'minecraft:polished_deepslate':                 Mining{3.5, 1}
	'minecraft:deepslate_bricks':                   Mining{3.5, 1}
	'minecraft:deepslate_tiles':                    Mining{3.5, 1}
	'minecraft:cracked_deepslate_bricks':           Mining{3.5, 1}
	'minecraft:cracked_deepslate_tiles':            Mining{3.5, 1}
	'minecraft:chiseled_deepslate':                 Mining{3.5, 1}
	'minecraft:nether_brick':                       Mining{2.0, 1}
	'minecraft:red_nether_brick':                   Mining{2.0, 1}
	'minecraft:cracked_nether_bricks':              Mining{2.0, 1}
	'minecraft:chiseled_nether_bricks':             Mining{2.0, 1}
	'minecraft:blackstone':                         Mining{1.5, 1}
	'minecraft:polished_blackstone':                Mining{2.0, 1}
	'minecraft:polished_blackstone_bricks':         Mining{1.5, 1}
	'minecraft:cracked_polished_blackstone_bricks': Mining{1.5, 1}
	'minecraft:chiseled_polished_blackstone':       Mining{1.5, 1}
	'minecraft:gilded_blackstone':                  Mining{1.5, 1}
	'minecraft:basalt':                             Mining{1.25, 1}
	'minecraft:polished_basalt':                    Mining{1.25, 1}
	'minecraft:quartz_block':                       Mining{0.8, 1}
	'minecraft:chiseled_quartz_block':              Mining{0.8, 1}
	'minecraft:quartz_pillar':                      Mining{0.8, 1}
	'minecraft:smooth_quartz':                      Mining{2.0, 1}
	'minecraft:quartz_bricks':                      Mining{0.8, 1}
	'minecraft:chiseled_sandstone':                 Mining{0.8, 1}
	'minecraft:cut_sandstone':                      Mining{0.8, 1}
	'minecraft:smooth_sandstone':                   Mining{2.0, 1}
	'minecraft:red_sandstone':                      Mining{0.8, 1}
	'minecraft:chiseled_red_sandstone':             Mining{0.8, 1}
	'minecraft:cut_red_sandstone':                  Mining{0.8, 1}
	'minecraft:smooth_red_sandstone':               Mining{2.0, 1}
	'minecraft:prismarine':                         Mining{1.5, 1}
	'minecraft:prismarine_bricks':                  Mining{1.5, 1}
	'minecraft:dark_prismarine':                    Mining{1.5, 1}
	'minecraft:purpur_pillar':                      Mining{1.5, 1}
	'minecraft:polished_tuff':                      Mining{1.5, 1}
	'minecraft:tuff_bricks':                        Mining{1.5, 1}
	'minecraft:chiseled_tuff':                      Mining{1.5, 1}
	'minecraft:chiseled_tuff_bricks':               Mining{1.5, 1}
	'minecraft:amethyst_block':                     Mining{1.5, 1}
	'minecraft:crimson_nylium':                     Mining{0.4, 1}
	'minecraft:warped_nylium':                      Mining{0.4, 1}
	'minecraft:quartz_ore':                         Mining{3.0, 1}
	'minecraft:nether_gold_ore':                    Mining{3.0, 1}
	'minecraft:deepslate_coal_ore':                 Mining{4.5, 1}
	'minecraft:deepslate_copper_ore':               Mining{4.5, 2}
	'minecraft:deepslate_iron_ore':                 Mining{4.5, 2}
	'minecraft:deepslate_lapis_ore':                Mining{4.5, 2}
	'minecraft:deepslate_gold_ore':                 Mining{4.5, 3}
	'minecraft:deepslate_diamond_ore':              Mining{4.5, 3}
	'minecraft:deepslate_emerald_ore':              Mining{4.5, 3}
	'minecraft:deepslate_redstone_ore':             Mining{4.5, 3}
	'minecraft:raw_iron_block':                     Mining{5.0, 2}
	'minecraft:raw_copper_block':                   Mining{5.0, 2}
	'minecraft:raw_gold_block':                     Mining{5.0, 3}
	'minecraft:ancient_debris':                     Mining{30.0, 4}
	'minecraft:netherite_block':                    Mining{50.0, 4}
	'minecraft:crying_obsidian':                    Mining{50.0, 4}
	'minecraft:sea_lantern':                        Mining{0.3, 0}
	'minecraft:ochre_froglight':                    Mining{0.3, 0}
	'minecraft:pearlescent_froglight':              Mining{0.3, 0}
	'minecraft:verdant_froglight':                  Mining{0.3, 0}
	'minecraft:honeycomb_block':                    Mining{0.6, 0}
	'minecraft:packed_mud':                         Mining{1.0, 0}
	'minecraft:slime':                              Mining{0.0, 0}
	'minecraft:honey_block':                        Mining{0.0, 0}
	'minecraft:dried_kelp_block':                   Mining{0.5, 0}
	'minecraft:sponge':                             Mining{0.6, 0}
	'minecraft:wet_sponge':                         Mining{0.6, 0}
	'minecraft:moss_block':                         Mining{0.1, 0}
	'minecraft:pale_moss_block':                    Mining{0.1, 0}
	'minecraft:nether_wart_block':                  Mining{1.0, 0}
	'minecraft:warped_wart_block':                  Mining{1.0, 0}
	'minecraft:shroomlight':                        Mining{1.0, 0}
	'minecraft:coarse_dirt':                        Mining{0.5, 0}
	'minecraft:podzol':                             Mining{0.5, 0}
	'minecraft:mycelium':                           Mining{0.6, 0}
	'minecraft:dirt_with_roots':                    Mining{0.5, 0}
	'minecraft:grass_path':                         Mining{0.65, 0}
	'minecraft:mud':                                Mining{0.5, 0}
}

pub fn pickaxe(name string) (int, int, int) {
	return match name {
		'minecraft:wooden_pickaxe' { 1, 2, 59 }
		'minecraft:golden_pickaxe' { 1, 12, 32 }
		'minecraft:stone_pickaxe' { 2, 4, 131 }
		'minecraft:copper_pickaxe' { 2, 5, 190 }
		'minecraft:iron_pickaxe' { 3, 6, 250 }
		'minecraft:diamond_pickaxe' { 4, 8, 1561 }
		'minecraft:netherite_pickaxe' { 4, 9, 2031 }
		else { 0, 1, 0 }
	}
}

pub struct BlockLoot {
pub:
	item_name string
	min_count int = 1
	max_count int = 1
}

pub fn loot_for_block(identifier string) ?BlockLoot {
	if identifier == 'minecraft:stone' {
		return BlockLoot{
			item_name: 'minecraft:cobblestone'
		}
	}
	if identifier == 'minecraft:grass_block' {
		return BlockLoot{
			item_name: 'minecraft:dirt'
		}
	}
	if identifier == 'minecraft:coal_ore' {
		return BlockLoot{
			item_name: 'minecraft:coal'
		}
	}
	if identifier == 'minecraft:diamond_ore' {
		return BlockLoot{
			item_name: 'minecraft:diamond'
		}
	}
	if identifier == 'minecraft:emerald_ore' {
		return BlockLoot{
			item_name: 'minecraft:emerald'
		}
	}
	if identifier == 'minecraft:redstone_ore' {
		return BlockLoot{
			item_name: 'minecraft:redstone'
			min_count: 4
			max_count: 5
		}
	}
	if identifier == 'minecraft:lapis_ore' {
		return BlockLoot{
			item_name: 'minecraft:lapis_lazuli'
			min_count: 4
			max_count: 9
		}
	}
	if identifier == 'minecraft:iron_ore' {
		return BlockLoot{
			item_name: 'minecraft:raw_iron'
		}
	}
	if identifier == 'minecraft:gold_ore' {
		return BlockLoot{
			item_name: 'minecraft:raw_gold'
		}
	}
	if identifier == 'minecraft:copper_ore' {
		return BlockLoot{
			item_name: 'minecraft:raw_copper'
			min_count: 2
			max_count: 5
		}
	}
	return building_loot(identifier)
}

fn single_loot(item_name string) BlockLoot {
	return BlockLoot{
		item_name: item_name
	}
}

fn ranged_loot(item_name string, min_count int, max_count int) BlockLoot {
	return BlockLoot{
		item_name: item_name
		min_count: min_count
		max_count: max_count
	}
}

fn building_loot(identifier string) ?BlockLoot {
	if identifier.ends_with('_stained_glass') || identifier.ends_with('_stained_glass_pane') {
		return single_loot('')
	}
	return match identifier {
		'minecraft:deepslate' { single_loot('minecraft:cobbled_deepslate') }
		'minecraft:deepslate_coal_ore' { single_loot('minecraft:coal') }
		'minecraft:deepslate_iron_ore' { single_loot('minecraft:raw_iron') }
		'minecraft:deepslate_gold_ore' { single_loot('minecraft:raw_gold') }
		'minecraft:deepslate_copper_ore' { ranged_loot('minecraft:raw_copper', 2, 5) }
		'minecraft:deepslate_diamond_ore' { single_loot('minecraft:diamond') }
		'minecraft:deepslate_emerald_ore' { single_loot('minecraft:emerald') }
		'minecraft:deepslate_lapis_ore' { ranged_loot('minecraft:lapis_lazuli', 4, 9) }
		'minecraft:deepslate_redstone_ore' { ranged_loot('minecraft:redstone', 4, 5) }
		'minecraft:quartz_ore' { single_loot('minecraft:quartz') }
		'minecraft:nether_gold_ore' { ranged_loot('minecraft:gold_nugget', 2, 6) }
		'minecraft:crimson_nylium', 'minecraft:warped_nylium' {
			single_loot('minecraft:netherrack')
		}
		'minecraft:podzol', 'minecraft:mycelium', 'minecraft:grass_path' {
			single_loot('minecraft:dirt')
		}
		'minecraft:glowstone' { ranged_loot('minecraft:glowstone_dust', 2, 4) }
		'minecraft:sea_lantern' { ranged_loot('minecraft:prismarine_crystals', 2, 3) }
		'minecraft:clay' { ranged_loot('minecraft:clay_ball', 4, 4) }
		'minecraft:snow' { ranged_loot('minecraft:snowball', 4, 4) }
		'minecraft:bookshelf' { ranged_loot('minecraft:book', 3, 3) }
		'minecraft:melon_block' { ranged_loot('minecraft:melon_slice', 3, 7) }
		'minecraft:glass', 'minecraft:glass_pane' { single_loot('') }
		else { none }
	}
}

pub struct BlockExperience {
pub:
	min_amount int
	max_amount int
}

pub fn experience_for_block(identifier string) ?BlockExperience {
	return match identifier {
		'minecraft:coal_ore', 'minecraft:deepslate_coal_ore' { BlockExperience{0, 2} }
		'minecraft:diamond_ore', 'minecraft:deepslate_diamond_ore' { BlockExperience{3, 7} }
		'minecraft:emerald_ore', 'minecraft:deepslate_emerald_ore' { BlockExperience{3, 7} }
		'minecraft:lapis_ore', 'minecraft:deepslate_lapis_ore' { BlockExperience{2, 5} }
		'minecraft:redstone_ore', 'minecraft:deepslate_redstone_ore' { BlockExperience{1, 5} }
		'minecraft:nether_gold_ore' { BlockExperience{0, 1} }
		'minecraft:quartz_ore' { BlockExperience{2, 5} }
		else { none }
	}
}
