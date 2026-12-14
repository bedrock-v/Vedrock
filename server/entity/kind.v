module entity

pub enum MobCategory {
	other
	animal
	monster
	water
	ambient
	boss
	utility
}

pub enum MobMovement {
	walk
	swim
	fly
	climb
	hop
	stationary
}

pub struct Kind {
pub:
	name     string
	category MobCategory
	movement MobMovement
	health   f32
	speed    f32
	damage   f32
	width    f32
	height   f32
	eye      f32
}

struct Registry {
mut:
	kinds map[string]Kind
}

const registry = build()

pub fn identifiers() []string {
	mut ids := ['minecraft:player']
	for name, _ in registry.kinds {
		ids << 'minecraft:' + name
	}
	return ids
}

fn build() Registry {
	mut r := Registry{}
	register_mobs(mut r)
	r.mob('villager_v2', .animal, 20, 0.1, 0, 0.6, 1.95, 1.62)
	r.mob('wandering_trader', .animal, 20, 0.1, 0, 0.6, 1.95, 1.62)
	r.mob('boat', .utility, 4, 0.35, 0, 1.4, 0.6, 0.4)
	r.mob('minecart', .utility, 4, 0.4, 0, 1, 0.7, 0.4)
	r.mob('snowball', .utility, 1, 1.5, 0, 0.25, 0.25, 0.1)
	r.mob('tnt', .utility, 1, 0, 0, 1, 1, 0.5)
	r.mob('lightning_bolt', .utility, 1, 0, 0, 1, 1, 0.5)
	r.mob('item', .utility, 1, 0, 0, 0.25, 0.25, 0.1)
	r.mob('xp_orb', .utility, 1, 0, 0, 0.25, 0.25, 0.1)
	return r
}

pub fn kind(name string) ?Kind {
	return registry.kinds[name.trim_string_left('minecraft:')] or { return none }
}

fn (mut r Registry) mob(name string, category MobCategory, health f32, speed f32, damage f32, width f32, height f32, eye f32) {
	movement := match name {
		'bat', 'parrot', 'bee', 'allay', 'ghast', 'blaze', 'phantom', 'vex', 'wither',
		'ender_dragon', 'happy_ghast' {
			MobMovement.fly
		}
		'spider', 'cave_spider' { MobMovement.climb }
		'rabbit', 'slime', 'magma_cube', 'frog' { MobMovement.hop }
		'armor_stand', 'shulker' { MobMovement.stationary }
		'guardian', 'elder_guardian' { MobMovement.swim }
		else {
			if category == .water { MobMovement.swim } else { MobMovement.walk }
		}
	}
	r.kinds[name] = Kind{name, category, movement, health, speed, damage, width, height, eye}
}

// Dimensions and movement per tick approximate adult mobs.
fn register_mobs(mut r Registry) {
	r.mob('pig', .animal, 10, 0.08, 0, 0.9, 0.9, 0.75)
	r.mob('cow', .animal, 10, 0.08, 0, 0.9, 1.4, 1.18)
	r.mob('mooshroom', .animal, 10, 0.08, 0, 0.9, 1.4, 1.18)
	r.mob('chicken', .animal, 4, 0.09, 0, 0.4, 0.7, 0.6)
	r.mob('sheep', .animal, 8, 0.08, 0, 0.9, 1.3, 1.23)
	r.mob('rabbit', .animal, 3, 0.12, 0, 0.4, 0.5, 0.43)
	r.mob('horse', .animal, 22, 0.14, 0, 1.4, 1.6, 1.52)
	r.mob('donkey', .animal, 22, 0.11, 0, 1.4, 1.5, 1.42)
	r.mob('mule', .animal, 22, 0.12, 0, 1.4, 1.6, 1.52)
	r.mob('skeleton_horse', .animal, 15, 0.13, 0, 1.4, 1.6, 1.52)
	r.mob('zombie_horse', .animal, 15, 0.13, 0, 1.4, 1.6, 1.52)
	r.mob('camel', .animal, 32, 0.1, 0, 1.7, 2.38, 2.27)
	r.mob('llama', .animal, 22, 0.1, 1, 0.9, 1.87, 1.78)
	r.mob('goat', .animal, 10, 0.12, 0, 0.9, 1.3, 1.1)
	r.mob('cat', .animal, 10, 0.12, 0, 0.6, 0.7, 0.56)
	r.mob('ocelot', .animal, 10, 0.13, 0, 0.6, 0.7, 0.56)
	r.mob('wolf', .animal, 8, 0.15, 4, 0.6, 0.85, 0.68)
	r.mob('fox', .animal, 20, 0.13, 0, 0.6, 0.7, 0.4)
	r.mob('polar_bear', .animal, 30, 0.13, 6, 1.4, 1.4, 1.2)
	r.mob('panda', .animal, 20, 0.08, 6, 1.3, 1.25, 1.1)
	r.mob('frog', .animal, 10, 0.09, 0, 0.5, 0.5, 0.42)
	r.mob('turtle', .animal, 30, 0.04, 0, 1.2, 0.4, 0.34)
	r.mob('armadillo', .animal, 12, 0.08, 0, 0.7, 0.65, 0.55)
	r.mob('sniffer', .animal, 14, 0.06, 0, 1.9, 1.75, 1.05)
	r.mob('bee', .animal, 10, 0.12, 2, 0.7, 0.6, 0.3)
	r.mob('parrot', .animal, 6, 0.1, 0, 0.5, 0.9, 0.54)
	r.mob('bat', .ambient, 6, 0.12, 0, 0.5, 0.9, 0.45)

	r.mob('cod', .water, 3, 0.09, 0, 0.5, 0.3, 0.2)
	r.mob('salmon', .water, 3, 0.11, 0, 0.7, 0.4, 0.26)
	r.mob('pufferfish', .water, 3, 0.07, 0, 0.35, 0.35, 0.2)
	r.mob('tropicalfish', .water, 3, 0.09, 0, 0.5, 0.4, 0.26)
	r.mob('squid', .water, 10, 0.06, 0, 0.8, 0.8, 0.4)
	r.mob('glow_squid', .water, 10, 0.06, 0, 0.8, 0.8, 0.4)
	r.mob('dolphin', .water, 10, 0.18, 3, 0.9, 0.6, 0.3)
	r.mob('axolotl', .water, 14, 0.08, 0, 0.75, 0.42, 0.28)
	r.mob('tadpole', .water, 6, 0.06, 0, 0.4, 0.3, 0.2)
	r.mob('guardian', .monster, 30, 0.1, 6, 0.85, 0.85, 0.43)
	r.mob('elder_guardian', .monster, 80, 0.09, 8, 2, 2, 1)

	r.mob('zombie', .monster, 20, 0.14, 3, 0.6, 1.95, 1.74)
	r.mob('husk', .monster, 20, 0.14, 3, 0.6, 1.95, 1.74)
	r.mob('drowned', .monster, 20, 0.12, 3, 0.6, 1.95, 1.74)
	r.mob('zombie_villager_v2', .monster, 20, 0.14, 3, 0.6, 1.95, 1.74)
	r.mob('skeleton', .monster, 20, 0.15, 4, 0.6, 1.99, 1.74)
	r.mob('stray', .monster, 20, 0.15, 4, 0.6, 1.99, 1.74)
	r.mob('bogged', .monster, 16, 0.14, 4, 0.6, 1.99, 1.74)
	r.mob('spider', .monster, 16, 0.18, 2, 1.4, 0.9, 0.65)
	r.mob('cave_spider', .monster, 12, 0.18, 2, 0.7, 0.5, 0.45)
	r.mob('creeper', .monster, 20, 0.13, 3, 0.6, 1.7, 1.53)
	r.mob('slime', .monster, 4, 0.1, 2, 1.02, 1.02, 0.64)
	r.mob('silverfish', .monster, 8, 0.15, 1, 0.4, 0.3, 0.13)
	r.mob('phantom', .monster, 20, 0.2, 6, 0.9, 0.5, 0.25)
	r.mob('witch', .monster, 26, 0.14, 4, 0.6, 1.95, 1.62)
	r.mob('pillager', .monster, 24, 0.15, 5, 0.6, 1.95, 1.62)
	r.mob('vindicator', .monster, 24, 0.18, 13, 0.6, 1.95, 1.62)
	r.mob('evocation_illager', .monster, 24, 0.15, 6, 0.6, 1.95, 1.62)
	r.mob('ravager', .monster, 100, 0.16, 12, 1.95, 2.2, 1.9)
	r.mob('vex', .monster, 14, 0.2, 9, 0.4, 0.8, 0.52)
	r.mob('warden', .monster, 500, 0.18, 30, 0.9, 2.9, 2.55)
	r.mob('breeze', .monster, 30, 0.17, 3, 0.6, 1.77, 1.35)

	r.mob('zombie_pigman', .monster, 20, 0.14, 8, 0.6, 1.95, 1.74)
	r.mob('piglin', .monster, 16, 0.16, 5, 0.6, 1.95, 1.74)
	r.mob('piglin_brute', .monster, 50, 0.18, 13, 0.6, 1.95, 1.74)
	r.mob('hoglin', .monster, 40, 0.16, 6, 1.4, 1.4, 1.2)
	r.mob('zoglin', .monster, 40, 0.16, 6, 1.4, 1.4, 1.2)
	r.mob('strider', .animal, 20, 0.1, 0, 0.9, 1.7, 1.5)
	r.mob('blaze', .monster, 20, 0.12, 6, 0.6, 1.8, 1.53)
	r.mob('ghast', .monster, 10, 0.1, 6, 4, 4, 2.6)
	r.mob('magma_cube', .monster, 4, 0.12, 3, 1.02, 1.02, 0.64)
	r.mob('wither_skeleton', .monster, 20, 0.16, 8, 0.7, 2.4, 2.1)
	r.mob('enderman', .monster, 40, 0.18, 7, 0.6, 2.9, 2.55)
	r.mob('endermite', .monster, 8, 0.14, 2, 0.4, 0.3, 0.13)
	r.mob('shulker', .monster, 30, 0, 4, 1, 1, 0.5)

	r.mob('wither', .boss, 450, 0.2, 8, 0.9, 3.5, 3)
	r.mob('ender_dragon', .boss, 200, 0.3, 10, 16, 8, 4)
	r.mob('iron_golem', .utility, 100, 0.13, 15, 1.4, 2.7, 2.4)
	r.mob('snow_golem', .utility, 4, 0.1, 0, 0.7, 1.9, 1.7)
	r.mob('copper_golem', .utility, 12, 0.1, 0, 0.5, 1.4, 1.2)
	r.mob('allay', .utility, 20, 0.12, 0, 0.35, 0.6, 0.36)
	r.mob('happy_ghast', .utility, 20, 0.1, 0, 4, 4, 2.6)
	r.mob('armor_stand', .utility, 6, 0, 0, 0.5, 1.975, 1.78)
}
