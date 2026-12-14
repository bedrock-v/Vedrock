module entity

import math
import rand

// TradeItem is one side of a trade: an item id and how many of it.
pub struct TradeItem {
pub:
	name  string
	count int
}

// TradeOffer is one entry in a trader's offer list. buy_b is optional and
// an empty name means there is none.
pub struct TradeOffer {
pub:
	buy_a            TradeItem
	buy_b            TradeItem
	sell             TradeItem
	max_uses         int
	trader_exp       int
	price_multiplier f32
	// tier is the zero based villager level the offer unlocks at.
	tier int
pub mut:
	uses   int
	demand int
}

// price returns how many of buy_a the offer currently costs. Demand pushes
// the price up after an offer sold out, the same way vanilla does it.
pub fn (o &TradeOffer) price() int {
	base := o.buy_a.count
	extra := int(math.floor(f64(base) * f64(o.demand) * f64(o.price_multiplier)))
	mut price := base + if extra > 0 { extra } else { 0 }
	if price < 1 {
		price = 1
	}
	if price > 64 {
		price = 64
	}
	return price
}

// disabled reports whether the offer is sold out until the next restock.
pub fn (o &TradeOffer) disabled() bool {
	return o.uses >= o.max_uses
}

// restock refills the offer and folds this cycle's sales into demand.
pub fn (mut o TradeOffer) restock() {
	o.demand = o.demand + o.uses - (o.max_uses - o.uses)
	if o.demand < 0 {
		o.demand = 0
	}
	o.uses = 0
}

// trade_level_experience is the experience each villager level starts at,
// novice through master.
pub const trade_level_experience = [0, 10, 70, 150, 250]

pub const max_trade_level = 5

// level_for_experience returns the villager level experience reaches.
pub fn level_for_experience(experience int) int {
	mut level := 1
	for i, needed in trade_level_experience {
		if experience >= needed {
			level = i + 1
		}
	}
	return level
}

// offers_per_level is how many offers a villager picks from each level's
// pool when it reaches that level.
const offers_per_level = 2

struct TradeTemplate {
	buy_a      TradeItem
	buy_b      TradeItem
	sell       TradeItem
	max_uses   int
	multiplier f32
}

fn buys(name string, count int) TradeTemplate {
	return TradeTemplate{
		buy_a:      TradeItem{name, count}
		sell:       TradeItem{'minecraft:emerald', 1}
		max_uses:   16
		multiplier: 0.05
	}
}

fn sells(emeralds int, name string, count int) TradeTemplate {
	return TradeTemplate{
		buy_a:      TradeItem{'minecraft:emerald', emeralds}
		sell:       TradeItem{name, count}
		max_uses:   12
		multiplier: 0.05
	}
}

fn sells_gear(emeralds int, name string) TradeTemplate {
	return TradeTemplate{
		buy_a:      TradeItem{'minecraft:emerald', emeralds}
		sell:       TradeItem{name, 1}
		max_uses:   3
		multiplier: 0.2
	}
}

fn converts(emeralds int, input string, input_count int, output string, output_count int) TradeTemplate {
	return TradeTemplate{
		buy_a:      TradeItem{'minecraft:emerald', emeralds}
		buy_b:      TradeItem{input, input_count}
		sell:       TradeItem{output, output_count}
		max_uses:   16
		multiplier: 0.05
	}
}

// trader_exp_for_tier is what one trade at tier is worth to the villager.
fn trader_exp_for_tier(tier int) int {
	return match tier {
		0 { 2 }
		1 { 10 }
		2 { 20 }
		else { 30 }
	}
}

// profession_trades lists each level's offer pool for a profession. The pools
// follow vanilla's tables but leave out the offers that need enchanted,
// dyed or otherwise NBT carrying items.
fn profession_trades(p Profession) [][]TradeTemplate {
	return match p {
		.farmer {
			[
				[buys('minecraft:wheat', 20), buys('minecraft:potato', 26),
					buys('minecraft:carrot', 22), buys('minecraft:beetroot', 15),
					sells(1, 'minecraft:bread', 6)],
				[buys('minecraft:pumpkin', 6), sells(1, 'minecraft:pumpkin_pie', 4),
					sells(1, 'minecraft:apple', 4)],
				[buys('minecraft:melon_block', 4), sells(3, 'minecraft:cookie', 18)],
				[sells(1, 'minecraft:cake', 1), sells(1, 'minecraft:mushroom_stew', 1)],
				[sells(3, 'minecraft:golden_carrot', 3),
					sells(4, 'minecraft:glistering_melon_slice', 3)],
			]
		}
		.fisherman {
			[
				[buys('minecraft:string', 20), buys('minecraft:coal', 10),
					converts(1, 'minecraft:cod', 6, 'minecraft:cooked_cod', 6),
					sells(3, 'minecraft:cod_bucket', 1)],
				[buys('minecraft:cod', 15),
					converts(1, 'minecraft:salmon', 6, 'minecraft:cooked_salmon', 6),
					sells(2, 'minecraft:campfire', 1)],
				[buys('minecraft:salmon', 13)],
				[buys('minecraft:tropical_fish', 6)],
				[buys('minecraft:pufferfish', 4)],
			]
		}
		.shepherd {
			[
				[buys('minecraft:white_wool', 18), buys('minecraft:brown_wool', 18),
					buys('minecraft:black_wool', 18), buys('minecraft:gray_wool', 18),
					sells(2, 'minecraft:shears', 1)],
				[buys('minecraft:black_dye', 12), buys('minecraft:gray_dye', 12),
					sells(1, 'minecraft:white_wool', 1), sells(1, 'minecraft:white_carpet', 4)],
				[buys('minecraft:yellow_dye', 12), buys('minecraft:red_dye', 12),
					sells(3, 'minecraft:bed', 1)],
				[buys('minecraft:brown_dye', 12), buys('minecraft:blue_dye', 12)],
				[sells(2, 'minecraft:painting', 3)],
			]
		}
		.fletcher {
			[
				[buys('minecraft:stick', 32), sells(1, 'minecraft:arrow', 16),
					converts(1, 'minecraft:gravel', 10, 'minecraft:flint', 10)],
				[buys('minecraft:flint', 26), sells_gear(2, 'minecraft:bow')],
				[buys('minecraft:string', 14), sells_gear(3, 'minecraft:crossbow')],
				[buys('minecraft:feather', 24)],
				[buys('minecraft:tripwire_hook', 8)],
			]
		}
		.librarian {
			[
				[buys('minecraft:paper', 24), sells(9, 'minecraft:bookshelf', 1)],
				[buys('minecraft:book', 4), sells(1, 'minecraft:lantern', 1)],
				[buys('minecraft:ink_sac', 5), sells(1, 'minecraft:glass', 4)],
				[buys('minecraft:writable_book', 2), sells(5, 'minecraft:clock', 1),
					sells(4, 'minecraft:compass', 1)],
				[sells(20, 'minecraft:name_tag', 1)],
			]
		}
		.cartographer {
			[
				[buys('minecraft:paper', 24), sells(7, 'minecraft:empty_map', 1)],
				[buys('minecraft:glass_pane', 11)],
				[buys('minecraft:compass', 1)],
				[sells(7, 'minecraft:frame', 1)],
				[sells(8, 'minecraft:globe_banner_pattern', 1)],
			]
		}
		.cleric {
			[
				[buys('minecraft:rotten_flesh', 32), sells(1, 'minecraft:redstone', 2)],
				[buys('minecraft:gold_ingot', 3), sells(1, 'minecraft:lapis_lazuli', 1)],
				[buys('minecraft:rabbit_foot', 2), sells(4, 'minecraft:glowstone', 1)],
				[buys('minecraft:glass_bottle', 9), sells(5, 'minecraft:ender_pearl', 1)],
				[buys('minecraft:nether_wart', 22), sells(3, 'minecraft:experience_bottle', 1)],
			]
		}
		.armorer {
			[
				[buys('minecraft:coal', 15), sells_gear(7, 'minecraft:iron_leggings'),
					sells_gear(4, 'minecraft:iron_boots'), sells_gear(5, 'minecraft:iron_helmet'),
					sells_gear(9, 'minecraft:iron_chestplate')],
				[buys('minecraft:iron_ingot', 4), sells(36, 'minecraft:bell', 1),
					sells_gear(3, 'minecraft:chainmail_boots'),
					sells_gear(7, 'minecraft:chainmail_leggings')],
				[buys('minecraft:lava_bucket', 1), sells_gear(1, 'minecraft:chainmail_helmet'),
					sells_gear(4, 'minecraft:chainmail_chestplate'), sells_gear(5, 'minecraft:shield')],
				[buys('minecraft:diamond', 1)],
				[sells_gear(19, 'minecraft:diamond_helmet')],
			]
		}
		.weaponsmith {
			[
				[buys('minecraft:coal', 15), sells_gear(3, 'minecraft:iron_axe')],
				[buys('minecraft:iron_ingot', 4), sells(36, 'minecraft:bell', 1)],
				[buys('minecraft:flint', 24)],
				[buys('minecraft:diamond', 1)],
				[sells_gear(13, 'minecraft:diamond_axe')],
			]
		}
		.toolsmith {
			[
				[buys('minecraft:coal', 15), sells_gear(1, 'minecraft:stone_axe'),
					sells_gear(1, 'minecraft:stone_shovel'), sells_gear(1, 'minecraft:stone_pickaxe'),
					sells_gear(1, 'minecraft:stone_hoe')],
				[buys('minecraft:iron_ingot', 4), sells(36, 'minecraft:bell', 1)],
				[buys('minecraft:flint', 30)],
				[buys('minecraft:diamond', 1)],
				[sells_gear(13, 'minecraft:diamond_pickaxe')],
			]
		}
		.butcher {
			[
				[buys('minecraft:chicken', 14), buys('minecraft:porkchop', 7),
					buys('minecraft:rabbit', 4), sells(1, 'minecraft:rabbit_stew', 1)],
				[buys('minecraft:coal', 15), sells(1, 'minecraft:cooked_porkchop', 5),
					sells(1, 'minecraft:cooked_chicken', 8)],
				[buys('minecraft:mutton', 7), buys('minecraft:beef', 10)],
				[buys('minecraft:dried_kelp_block', 10)],
				[buys('minecraft:sweet_berries', 10)],
			]
		}
		.leatherworker {
			[
				[buys('minecraft:leather', 6)],
				[buys('minecraft:flint', 26)],
				[buys('minecraft:rabbit_hide', 9)],
				[buys('minecraft:turtle_scute', 4), sells_gear(6, 'minecraft:saddle')],
				[sells_gear(6, 'minecraft:saddle')],
			]
		}
		.mason {
			[
				[buys('minecraft:clay_ball', 10), sells(1, 'minecraft:brick', 10)],
				[buys('minecraft:stone', 20), sells(1, 'minecraft:chiseled_stone_bricks', 4)],
				[buys('minecraft:granite', 16), buys('minecraft:andesite', 16),
					buys('minecraft:diorite', 16), sells(1, 'minecraft:polished_andesite', 4)],
				[buys('minecraft:quartz', 12), sells(1, 'minecraft:quartz_block', 1)],
				[sells(1, 'minecraft:quartz_pillar', 1)],
			]
		}
		else {
			[][]TradeTemplate{}
		}
	}
}

// wandering_trader_trades is the wandering trader's offer pool. It picks
// wandering_common_offers from the first list and one from the second.
fn wandering_trader_trades() [][]TradeTemplate {
	return [
		[sells(1, 'minecraft:fern', 1), sells(1, 'minecraft:sugar_cane', 1),
			sells(1, 'minecraft:pumpkin', 1), sells(1, 'minecraft:vine', 1),
			sells(1, 'minecraft:brown_mushroom', 1), sells(1, 'minecraft:red_mushroom', 1),
			sells(1, 'minecraft:lily_pad', 2), sells(1, 'minecraft:sand', 8),
			sells(1, 'minecraft:red_sand', 4), sells(1, 'minecraft:wheat_seeds', 1),
			sells(1, 'minecraft:beetroot_seeds', 1), sells(1, 'minecraft:pumpkin_seeds', 1),
			sells(1, 'minecraft:melon_seeds', 1), sells(1, 'minecraft:oak_sapling', 1),
			sells(1, 'minecraft:cactus', 1), sells(1, 'minecraft:dandelion', 1),
			sells(3, 'minecraft:glowstone', 1), sells(5, 'minecraft:blue_ice', 1),
			sells(3, 'minecraft:packed_ice', 1)],
		[sells(5, 'minecraft:tropical_fish_bucket', 1), sells(5, 'minecraft:pufferfish_bucket', 1),
			sells(1, 'minecraft:gunpowder', 1), sells(6, 'minecraft:podzol', 3)],
	]
}

const wandering_common_offers = 5

fn template_offer(t TradeTemplate, tier int) TradeOffer {
	return TradeOffer{
		buy_a:            t.buy_a
		buy_b:            t.buy_b
		sell:             t.sell
		max_uses:         t.max_uses
		trader_exp:       trader_exp_for_tier(tier)
		price_multiplier: t.multiplier
		tier:             tier
	}
}

// pick_offers draws up to n distinct offers from pool at random.
fn pick_offers(pool []TradeTemplate, n int, tier int) []TradeOffer {
	mut indexes := []int{len: pool.len, init: index}
	rand.shuffle(mut indexes) or {}
	mut out := []TradeOffer{}
	for i in indexes {
		if out.len >= n {
			break
		}
		out << template_offer(pool[i], tier)
	}
	return out
}

// offers_for_level generates the offers a profession unlocks at level.
pub fn offers_for_level(p Profession, level int) []TradeOffer {
	pools := profession_trades(p)
	tier := level - 1
	if tier < 0 || tier >= pools.len {
		return []TradeOffer{}
	}
	return pick_offers(pools[tier], offers_per_level, tier)
}

// wandering_trader_offers generates a fresh wandering trader offer list.
pub fn wandering_trader_offers() []TradeOffer {
	pools := wandering_trader_trades()
	mut out := pick_offers(pools[0], wandering_common_offers, 0)
	out << pick_offers(pools[1], 1, 0)
	return out
}
