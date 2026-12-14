module generator

import server.world.block

fn byte_state(key string, value u8) block.Property {
	return block.Property{key, block.Value(value)}
}

fn int_state(key string, value int) block.Property {
	return block.Property{key, block.Value(i32(value))}
}

fn string_state(key string, value string) block.Property {
	return block.Property{key, block.Value(value)}
}

pub struct Block {
pub:
	id int
}

pub fn new_block(name string) Block {
	id := block.vanilla().first(name) or { return Block{int(block.vanilla().air)} }
	return Block{int(id)}
}

pub fn new_block_with_states(name string, properties []block.Property) Block {
	id := block.vanilla().id(block.State{name, properties}) or { return new_block(name) }
	return Block{int(id)}
}

pub const air = new_block('minecraft:air')
pub const stone = new_block('minecraft:stone')
pub const cobblestone = new_block('minecraft:cobblestone')
pub const mossy_cobblestone = new_block('minecraft:mossy_cobblestone')
pub const oak_leaves = new_block('minecraft:oak_leaves')
pub const spruce_leaves = new_block('minecraft:spruce_leaves')
pub const water = new_block('minecraft:water')
pub const lava = new_block('minecraft:lava')
pub const dirt = new_block('minecraft:dirt')
pub const grass_block = new_block('minecraft:grass_block')
pub const sand = new_block('minecraft:sand')
pub const snow = new_block('minecraft:snow')

pub const short_grass = new_block('minecraft:short_grass')
pub const fern = new_block('minecraft:fern')
pub const tall_grass_lower = new_block_with_states('minecraft:tall_grass', [
	byte_state('upper_block_bit', 0),
])
pub const tall_grass_upper = new_block_with_states('minecraft:tall_grass', [
	byte_state('upper_block_bit', 1),
])
pub const large_fern_lower = new_block_with_states('minecraft:large_fern', [
	byte_state('upper_block_bit', 0),
])
pub const large_fern_upper = new_block_with_states('minecraft:large_fern', [
	byte_state('upper_block_bit', 1),
])
pub const rose_bush_lower = new_block_with_states('minecraft:rose_bush', [
	byte_state('upper_block_bit', 0),
])
pub const rose_bush_upper = new_block_with_states('minecraft:rose_bush', [
	byte_state('upper_block_bit', 1),
])
pub const lilac_lower = new_block_with_states('minecraft:lilac', [
	byte_state('upper_block_bit', 0),
])
pub const lilac_upper = new_block_with_states('minecraft:lilac', [
	byte_state('upper_block_bit', 1),
])
pub const dandelion = new_block('minecraft:dandelion')
pub const poppy = new_block('minecraft:poppy')
pub const azure_bluet = new_block('minecraft:azure_bluet')
pub const oxeye_daisy = new_block('minecraft:oxeye_daisy')
pub const cornflower = new_block('minecraft:cornflower')
pub const blue_orchid = new_block('minecraft:blue_orchid')
pub const brown_mushroom = new_block('minecraft:brown_mushroom')
pub const red_mushroom = new_block('minecraft:red_mushroom')
pub const deadbush = new_block('minecraft:deadbush')
pub const waterlily = new_block('minecraft:waterlily')
pub const cactus = new_block_with_states('minecraft:cactus', [int_state('age', 0)])
pub const sugar_cane = new_block_with_states('minecraft:reeds', [int_state('age', 0)])
pub const pumpkins = [
	new_block_with_states('minecraft:pumpkin', [string_state('minecraft:cardinal_direction', 'south')]),
	new_block_with_states('minecraft:pumpkin', [string_state('minecraft:cardinal_direction', 'west')]),
	new_block_with_states('minecraft:pumpkin', [string_state('minecraft:cardinal_direction', 'north')]),
	new_block_with_states('minecraft:pumpkin', [string_state('minecraft:cardinal_direction', 'east')]),
]

pub const mob_spawner = new_block('minecraft:mob_spawner')
pub const chest_south = new_block_with_states('minecraft:chest', [
	string_state('minecraft:cardinal_direction', 'south'),
])
pub const oak_planks = new_block('minecraft:oak_planks')
pub const oak_slab = new_block_with_states('minecraft:oak_slab', [
	string_state('minecraft:vertical_half', 'bottom'),
])
pub const oak_fence = new_block_with_states('minecraft:oak_fence', [
	byte_state('minecraft:connection_east', 0),
	byte_state('minecraft:connection_north', 0),
	byte_state('minecraft:connection_south', 0),
	byte_state('minecraft:connection_west', 0),
])
pub const glass_pane = new_block_with_states('minecraft:glass_pane', [
	byte_state('minecraft:connection_east', 0),
	byte_state('minecraft:connection_north', 0),
	byte_state('minecraft:connection_south', 0),
	byte_state('minecraft:connection_west', 0),
])
// rail_direction 0 runs north to south, 1 east to west
pub const rail_north_south = new_block_with_states('minecraft:rail', [int_state('rail_direction', 0)])
pub const rail_east_west = new_block_with_states('minecraft:rail', [int_state('rail_direction', 1)])
pub const cobweb = new_block('minecraft:web')
pub const torch_standing = new_block_with_states('minecraft:torch', [
	string_state('torch_facing_direction', 'top'),
])
pub const stone_bricks = new_block('minecraft:stone_bricks')
pub const mossy_stone_bricks = new_block('minecraft:mossy_stone_bricks')
pub const cracked_stone_bricks = new_block('minecraft:cracked_stone_bricks')
pub const cut_sandstone = new_block('minecraft:cut_sandstone')
pub const chiseled_sandstone = new_block('minecraft:chiseled_sandstone')
pub const tnt = new_block_with_states('minecraft:tnt', [byte_state('explode_bit', 0)])
pub const stone_pressure_plate = new_block_with_states('minecraft:stone_pressure_plate', [
	int_state('redstone_signal', 0),
])
pub const grass_path = new_block('minecraft:grass_path')
pub const crafting_table = new_block('minecraft:crafting_table')
pub const bookshelf = new_block('minecraft:bookshelf')
pub const hay_block = new_block_with_states('minecraft:hay_block', [
	int_state('deprecated', 0),
	string_state('pillar_axis', 'y'),
])
pub const farmland_wet = new_block_with_states('minecraft:farmland', [
	int_state('moisturized_amount', 7),
])
pub const wheat_grown = new_block_with_states('minecraft:wheat', [int_state('growth', 7)])
pub const cobblestone_wall = new_block_with_states('minecraft:cobblestone_wall', [
	string_state('wall_connection_type_east', 'none'),
	string_state('wall_connection_type_north', 'none'),
	string_state('wall_connection_type_south', 'none'),
	string_state('wall_connection_type_west', 'none'),
	byte_state('wall_post_bit', 1),
])
