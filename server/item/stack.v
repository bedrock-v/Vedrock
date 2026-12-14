module item

import json2
import server.enchant

pub struct Definition {
pub:
	name            string
	id              i16
	version         int
	component_based bool
}

struct Palette {
	items []Definition
}

pub const definitions = load_items()
const by_name = index_items()

fn load_items() []Definition {
	data := $embed_file('../../data/item_palette.json').to_string()
	palette := json2.decode[Palette](data) or { panic(err) }
	return palette.items
}

fn index_items() map[string]i16 {
	mut ids := map[string]i16{}
	for entry in definitions {
		ids[entry.name] = entry.id
	}
	return ids
}

pub struct Stack {
pub:
	name       string
	count      int
	id         i32
	enchants   []enchant.Applied
	block_hash u32
	damage     int
	contents   []Stack
}

pub fn numeric(name string) ?i16 {
	return by_name[name] or { return none }
}

pub fn (s Stack) resized(count int) Stack {
	if count <= 0 {
		return Stack{}
	}
	return Stack{ ...s, count: count }
}
