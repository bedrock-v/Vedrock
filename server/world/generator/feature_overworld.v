module generator

// The overworld decorates in two passes. Terrain features (lakes, dungeons)
// run before trees so a lake never undercuts a trunk; vegetation and springs
// run after so plants find the ground trees left open.
// The lists are built by functions, not consts, so nothing here leans on the
// order block consts get initialised in.

fn grass_soil() []int {
	return [grass_block.id, dirt.id]
}

fn plants_of(blocks []Block) []Plant {
	return blocks.map(Plant{
		lower: it
	})
}

fn grass_patch(count int) FeatureEntry {
	return FeatureEntry{
		feature: PatchFeature{
			plants: plants_of([short_grass, short_grass, short_grass, short_grass, fern])
			soil:   grass_soil()
		}
		count:   count
	}
}

fn tall_grass_patch(rarity int) FeatureEntry {
	return FeatureEntry{
		feature: PatchFeature{
			plants: [Plant{tall_grass_lower, tall_grass_upper}]
			soil:   grass_soil()
			tries:  16
		}
		rarity:  rarity
	}
}

fn flower_patch(count int, flowers []Plant) FeatureEntry {
	return FeatureEntry{
		feature: PatchFeature{
			plants: flowers
			soil:   grass_soil()
			tries:  16
		}
		count:   count
	}
}

fn mushroom_patch(rarity int) FeatureEntry {
	return FeatureEntry{
		feature: PatchFeature{
			plants: plants_of([brown_mushroom, brown_mushroom, red_mushroom])
			soil:   grass_soil()
			tries:  8
			spread: 3
		}
		rarity:  rarity
	}
}

fn pumpkin_patch() FeatureEntry {
	return FeatureEntry{
		feature: PatchFeature{
			plants: plants_of(pumpkins)
			soil:   [grass_block.id]
			tries:  16
			spread: 4
		}
		rarity:  32
	}
}

fn sugar_cane_patch(count int) FeatureEntry {
	return FeatureEntry{
		feature: StackFeature{
			block:      sugar_cane
			soil:       [grass_block.id, dirt.id, sand.id]
			min_height: 2
			max_height: 4
			tries:      20
			spread:     4
			near_water: true
		}
		count:   count
	}
}

fn springs() []FeatureEntry {
	return [
		FeatureEntry{
			feature: SpringFeature{
				fluid: water
			}
			count:   50
		},
		FeatureEntry{
			feature: SpringFeature{
				fluid: lava
				max_y: 64
			}
			count:   20
		},
	]
}

fn meadow_flowers() []Plant {
	return plants_of([dandelion, dandelion, poppy, azure_bluet, oxeye_daisy, cornflower])
}

fn forest_flowers() []Plant {
	mut out := plants_of([dandelion, poppy])
	out << Plant{lilac_lower, lilac_upper}
	out << Plant{rose_bush_lower, rose_bush_upper}
	return out
}

fn new_normal_vegetation_decorator() Decorator {
	plains := [grass_patch(4), tall_grass_patch(2), flower_patch(2, meadow_flowers()),
		sugar_cane_patch(10), pumpkin_patch()]
	forest := [grass_patch(2), flower_patch(3, forest_flowers()), mushroom_patch(4),
		sugar_cane_patch(10), pumpkin_patch()]
	taiga := [
		FeatureEntry{
			feature: PatchFeature{
				plants: plants_of([fern, fern, short_grass])
				soil:   grass_soil()
			}
			count:   2
		},
		FeatureEntry{
			feature: PatchFeature{
				plants: [Plant{large_fern_lower, large_fern_upper}]
				soil:   grass_soil()
				tries:  16
			}
			rarity:  2
		},
		mushroom_patch(4),
		pumpkin_patch(),
	]
	desert := [
		FeatureEntry{
			feature: PatchFeature{
				plants: [Plant{
					lower: deadbush
				}]
				soil:   [sand.id]
				tries:  4
			}
			count:   2
		},
		FeatureEntry{
			feature: StackFeature{
				block:       cactus
				soil:        [sand.id]
				tries:       10
				spread:      7
				clear_sides: true
			}
			count:   3
		},
		sugar_cane_patch(10),
	]
	swamp := [
		grass_patch(5),
		flower_patch(1, [Plant{
			lower: blue_orchid
		}]),
		mushroom_patch(1),
		FeatureEntry{
			feature: PatchFeature{
				plants: [Plant{
					lower: waterlily
				}]
				soil:   [water.id]
				tries:  10
			}
			count:   4
		},
		sugar_cane_patch(10),
	]
	hills := [grass_patch(1), flower_patch(1, meadow_flowers()), mushroom_patch(8)]
	water_edge := [sugar_cane_patch(10)]

	mut d := Decorator{
		fallback: with_springs([grass_patch(1)])
	}
	d.biomes[plains_biome_id] = with_springs(plains)
	d.biomes[biome_forest] = with_springs(forest)
	d.biomes[biome_birch_forest] = with_springs(forest)
	d.biomes[biome_taiga] = with_springs(taiga)
	d.biomes[biome_desert] = with_springs(desert)
	d.biomes[biome_swampland] = with_springs(swamp)
	d.biomes[biome_extreme_hills] = with_springs(hills)
	d.biomes[biome_extreme_hills_edge] = with_springs(hills)
	d.biomes[biome_river] = with_springs(water_edge)
	d.biomes[biome_ocean] = with_springs(water_edge)
	d.biomes[biome_ice_plains] = springs()
	return d
}

fn with_springs(entries []FeatureEntry) []FeatureEntry {
	mut out := entries.clone()
	out << springs()
	return out
}

fn new_normal_terrain_decorator() Decorator {
	dungeons := FeatureEntry{
		feature: DungeonFeature{}
		count:   8
	}
	lava_lake := FeatureEntry{
		feature: LakeFeature{
			fluid:          lava
			underground:    true
			surface_rarity: 10
		}
		rarity:  8
	}
	water_lake := FeatureEntry{
		feature: LakeFeature{
			fluid: water
		}
		rarity:  4
	}
	mut d := Decorator{
		fallback: [water_lake, lava_lake, dungeons]
	}
	for biome in [biome_ocean, biome_river] {
		d.biomes[biome] = [lava_lake, dungeons]
	}
	d.biomes[biome_desert] = [
		FeatureEntry{
			feature: LakeFeature{
				fluid:   water
				surface: sand
			}
			rarity:  16
		},
		lava_lake,
		dungeons,
	]
	return d
}
