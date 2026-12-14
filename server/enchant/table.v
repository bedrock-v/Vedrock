module enchant

import math
import rand
import rand.config

// max_bookshelf_power is the most bookshelves an enchanting table counts.
pub const max_bookshelf_power = 15

// table_option_count is how many offers the enchanting table shows at once.
pub const table_option_count = 3

// TableEntry is what the enchanting table needs to know about one vanilla
// enchantment: how likely it is to be picked and which enchanting power each
// level sits in. Enchantments without an entry, curses, treasure and plugin
// enchantments alike, never come out of the table.
struct TableEntry {
	weight int
	// cost_base and cost_step give the lowest power a level appears at, as
	// cost_base + (level - 1) * cost_step, and cost_span how far past that it
	// still does. A cost_cap above zero replaces that upper bound outright.
	cost_base int
	cost_step int
	cost_span int
	cost_cap  int
	// group puts mutually exclusive enchantments together: two with the same
	// non-empty group never go on one item.
	group string
}

fn (e TableEntry) min_cost(level int) int {
	return e.cost_base + (level - 1) * e.cost_step
}

fn (e TableEntry) max_cost(level int) int {
	if e.cost_cap > 0 {
		return e.cost_cap
	}
	return e.min_cost(level) + e.cost_span
}

const table_entries = {
	id_protection:            TableEntry{
		weight:    10
		cost_base: 1
		cost_step: 11
		cost_span: 11
		group:     'protection'
	}
	id_fire_protection:       TableEntry{
		weight:    5
		cost_base: 10
		cost_step: 8
		cost_span: 8
		group:     'protection'
	}
	id_feather_falling:       TableEntry{
		weight:    5
		cost_base: 5
		cost_step: 6
		cost_span: 6
	}
	id_blast_protection:      TableEntry{
		weight:    2
		cost_base: 5
		cost_step: 8
		cost_span: 8
		group:     'protection'
	}
	id_projectile_protection: TableEntry{
		weight:    5
		cost_base: 3
		cost_step: 6
		cost_span: 6
		group:     'protection'
	}
	id_thorns:                TableEntry{
		weight:    1
		cost_base: 10
		cost_step: 20
		cost_span: 50
	}
	id_respiration:           TableEntry{
		weight:    2
		cost_base: 10
		cost_step: 10
		cost_span: 30
	}
	id_depth_strider:         TableEntry{
		weight:    2
		cost_base: 10
		cost_step: 10
		cost_span: 15
	}
	id_aqua_affinity:         TableEntry{
		weight:    2
		cost_base: 1
		cost_span: 40
	}
	id_sharpness:             TableEntry{
		weight:    10
		cost_base: 1
		cost_step: 11
		cost_span: 20
		group:     'damage'
	}
	id_smite:                 TableEntry{
		weight:    5
		cost_base: 5
		cost_step: 8
		cost_span: 20
		group:     'damage'
	}
	id_bane_of_arthropods:    TableEntry{
		weight:    5
		cost_base: 5
		cost_step: 8
		cost_span: 20
		group:     'damage'
	}
	id_knockback:             TableEntry{
		weight:    5
		cost_base: 5
		cost_step: 20
		cost_span: 50
	}
	id_fire_aspect:           TableEntry{
		weight:    2
		cost_base: 10
		cost_step: 20
		cost_span: 50
	}
	id_looting:               TableEntry{
		weight:    2
		cost_base: 15
		cost_step: 9
		cost_span: 50
	}
	id_efficiency:            TableEntry{
		weight:    10
		cost_base: 1
		cost_step: 10
		cost_span: 50
	}
	id_silk_touch:            TableEntry{
		weight:    1
		cost_base: 15
		cost_span: 50
		group:     'harvest'
	}
	id_unbreaking:            TableEntry{
		weight:    5
		cost_base: 5
		cost_step: 8
		cost_span: 50
	}
	id_fortune:               TableEntry{
		weight:    2
		cost_base: 15
		cost_step: 9
		cost_span: 50
		group:     'harvest'
	}
	id_power:                 TableEntry{
		weight:    10
		cost_base: 1
		cost_step: 10
		cost_span: 15
	}
	id_punch:                 TableEntry{
		weight:    2
		cost_base: 12
		cost_step: 20
		cost_span: 25
	}
	id_flame:                 TableEntry{
		weight:    2
		cost_base: 20
		cost_span: 30
	}
	id_infinity:              TableEntry{
		weight:    1
		cost_base: 20
		cost_span: 30
	}
	id_luck_of_the_sea:       TableEntry{
		weight:    2
		cost_base: 15
		cost_step: 9
		cost_span: 50
	}
	id_lure:                  TableEntry{
		weight:    2
		cost_base: 15
		cost_step: 9
		cost_span: 50
	}
	id_impaling:              TableEntry{
		weight:    2
		cost_base: 1
		cost_step: 8
		cost_span: 20
	}
	id_riptide:               TableEntry{
		weight:    2
		cost_base: 17
		cost_step: 7
		cost_cap:  50
		group:     'trident'
	}
	id_loyalty:               TableEntry{
		weight:    5
		cost_base: 12
		cost_step: 7
		cost_cap:  50
		group:     'trident'
	}
	id_channeling:            TableEntry{
		weight:    1
		cost_base: 25
		cost_cap:  50
	}
	id_multishot:             TableEntry{
		weight:    2
		cost_base: 20
		cost_cap:  50
		group:     'crossbow'
	}
	id_piercing:              TableEntry{
		weight:    10
		cost_base: 1
		cost_step: 10
		cost_cap:  50
		group:     'crossbow'
	}
	id_quick_charge:          TableEntry{
		weight:    5
		cost_base: 12
		cost_step: 20
		cost_cap:  50
	}
}

// riptide still goes with channeling's group partner loyalty, but not with
// channeling either. Groups cannot say that, so it is listed here.
const extra_conflicts = {
	id_riptide:    [id_channeling]
	id_channeling: [id_riptide]
}

// compatible reports whether two enchantments may sit on the same item.
pub fn compatible(a int, b int) bool {
	if a == b {
		return false
	}
	if b in extra_conflicts[a] or { []int{} } {
		return false
	}
	ea := table_entries[a] or { return true }
	eb := table_entries[b] or { return true }
	return ea.group == '' || ea.group != eb.group
}

// is_curse reports whether an enchantment is one a grindstone leaves on.
pub fn is_curse(eid int) bool {
	return eid == id_curse_of_binding || eid == id_curse_of_vanishing
}

// table_min_cost is the lowest enchanting power a level of an enchantment
// shows up at, 0 for one the table never offers. A grindstone pays experience
// back from it.
pub fn table_min_cost(eid int, level int) int {
	entry := table_entries[eid] or { return 0 }
	return entry.min_cost(level)
}

const tool_enchantability = {
	'wooden':    15
	'stone':     5
	'iron':      14
	'diamond':   10
	'golden':    22
	'netherite': 15
}

const armor_enchantability = {
	'leather':   15
	'chainmail': 12
	'iron':      9
	'golden':    25
	'diamond':   10
	'netherite': 15
	'turtle':    9
}

const tool_kinds = ['sword', 'pickaxe', 'axe', 'shovel', 'hoe']
const armor_kinds = ['helmet', 'chestplate', 'leggings', 'boots']
const single_enchantability = ['minecraft:bow', 'minecraft:crossbow', 'minecraft:trident',
	'minecraft:fishing_rod', 'minecraft:book']

// enchantability is how well an item takes enchantments at the table, which
// skews what it is offered. Items the table cannot enchant at all have none.
pub fn enchantability(item_id string) ?int {
	if item_id in single_enchantability {
		return 1
	}
	name := item_id.all_after('minecraft:')
	material := name.all_before('_')
	kind := name.all_after('_')
	if kind in tool_kinds {
		return tool_enchantability[material] or { return none }
	}
	if kind in armor_kinds {
		return armor_enchantability[material] or { return none }
	}
	return none
}

// TableOffer is one of the three rows an enchanting table shows: the level a
// player needs to pick it and what it puts on the item. The lapis and level
// price is the row's position plus one, not its requirement.
pub struct TableOffer {
pub:
	requirement  int
	enchantments []Applied
}

// table_offers works out the three rows for an item. The same seed, power and
// item always give the same rows, so offers do not change while a player puts
// the item in and takes it out again. An empty result means the item cannot be
// enchanted here.
pub fn table_offers(item_id string, seed u32, bookshelves int) []TableOffer {
	value := enchantability(item_id) or { return []TableOffer{} }
	power := math.min(math.max(bookshelves, 0), max_bookshelf_power)
	mut rng := rand.new_default(config.PRNGConfigStruct{
		seed_: [seed, ~seed]
	})
	base := rng.intn(8) or { 0 } + 1 + (power >> 1) + rng.intn(power + 1) or { 0 }
	costs := [math.max(base / 3, 1), base * 2 / 3 + 1, math.max(base, power * 2)]
	mut offers := []TableOffer{cap: table_option_count}
	for cost in costs {
		enchantments := pick_enchantments(mut rng, item_id, value, cost)
		if enchantments.len == 0 {
			return []TableOffer{}
		}
		offers << TableOffer{
			requirement:  cost
			enchantments: enchantments
		}
	}
	return offers
}

// pick_enchantments rolls the enchantments of one row. The first is always
// there; every extra one gets less likely as the power halves.
fn pick_enchantments(mut rng rand.PRNG, item_id string, value int, level int) []Applied {
	bonus := (rng.f64() + rng.f64() - 1.0) * 0.15
	mut power := level + 1 + rng.intn(value / 4 + 1) or { 0 } + rng.intn(value / 4 + 1) or { 0 }
	power = math.max(1, int(math.round(f64(power) + f64(power) * bonus)))
	mut available := available_enchantments(item_id, power)
	if available.len == 0 {
		return []Applied{}
	}
	mut picked := []Applied{}
	first := weighted_pick(mut rng, available)
	picked << first
	available = available.filter(compatible(it.eid, first.eid))
	for available.len > 0 && rng.intn(50) or { 50 } <= power {
		next := weighted_pick(mut rng, available)
		picked << next
		available = available.filter(compatible(it.eid, next.eid))
		power /= 2
	}
	return picked
}

// available_enchantments is every table enchantment that fits the item, each
// at the highest level whose cost window takes power. Books take any of them.
fn available_enchantments(item_id string, power int) []Applied {
	book := item_id == 'minecraft:book'
	mut ids := table_entries.keys()
	ids.sort()
	mut out := []Applied{}
	for id in ids {
		e := get(id) or { continue }
		if !book && !e.can_enchant(item_id) {
			continue
		}
		entry := table_entries[id] or { continue }
		for level := e.max_level(); level >= e.min_level(); level-- {
			if power >= entry.min_cost(level) && power <= entry.max_cost(level) {
				out << Applied{
					eid:   id
					level: level
				}
				break
			}
		}
	}
	return out
}

fn weighted_pick(mut rng rand.PRNG, from []Applied) Applied {
	mut total := 0
	for a in from {
		total += table_entries[a.eid] or { TableEntry{} }.weight
	}
	mut roll := rng.intn(math.max(total, 1)) or { 0 }
	for a in from {
		roll -= table_entries[a.eid] or { TableEntry{} }.weight
		if roll < 0 {
			return a
		}
	}
	return from[0]
}
