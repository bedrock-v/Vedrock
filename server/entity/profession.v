module entity

// Profession is a villager's job. The order matches the villager_v2 variant
// the client uses to pick its clothing, so it must not be reordered.
pub enum Profession {
	unemployed
	farmer
	fisherman
	shepherd
	fletcher
	librarian
	cartographer
	cleric
	armorer
	weaponsmith
	toolsmith
	butcher
	leatherworker
	mason
	nitwit
}

// VillagerType is the biome clothing a villager wears, in the client's
// mark_variant order.
pub enum VillagerType {
	plains
	desert
	jungle
	savanna
	snow
	swamp
	taiga
}

// profession_for_workstation returns the profession a job site block hands
// out.
pub fn profession_for_workstation(block_name string) ?Profession {
	return match block_name {
		'minecraft:composter' { .farmer }
		'minecraft:barrel' { .fisherman }
		'minecraft:loom' { .shepherd }
		'minecraft:fletching_table' { .fletcher }
		'minecraft:lectern' { .librarian }
		'minecraft:cartography_table' { .cartographer }
		'minecraft:brewing_stand' { .cleric }
		'minecraft:blast_furnace', 'minecraft:lit_blast_furnace' { .armorer }
		'minecraft:grindstone' { .weaponsmith }
		'minecraft:smithing_table' { .toolsmith }
		'minecraft:smoker', 'minecraft:lit_smoker' { .butcher }
		'minecraft:cauldron' { .leatherworker }
		'minecraft:stonecutter_block' { .mason }
		else { none }
	}
}
