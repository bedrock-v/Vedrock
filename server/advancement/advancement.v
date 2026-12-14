module advancement

// Trigger is the gameplay event a criterion waits for.
pub enum Trigger {
	block_broken
	block_placed
	item_crafted
	mob_killed
}

// Criterion is met by one trigger firing on a target. An empty target matches
// whatever the trigger fired on.
pub struct Criterion {
pub:
	trigger Trigger
	target  string
}

fn (c Criterion) matches(trigger Trigger, target string) bool {
	return c.trigger == trigger && (c.target == '' || c.target == target)
}

// Advancement is one node of a tree. requirements lists groups of criterion
// names: every group needs at least one of its names met. Left empty, every
// criterion is needed. A child is only granted once its parent is done.
pub struct Advancement {
pub:
	id                string
	parent            string
	title             string
	description       string
	criteria          map[string]Criterion
	requirements      [][]string
	reward_experience int
}

fn (a &Advancement) requirement_groups() [][]string {
	if a.requirements.len > 0 {
		return a.requirements
	}
	mut names := a.criteria.keys()
	names.sort()
	return names.map([it])
}

fn (a &Advancement) satisfied_by(met []string) bool {
	for group in a.requirement_groups() {
		if !group.any(it in met) {
			return false
		}
	}
	return true
}

// Registry holds every advancement the server tracks, in registration order so
// a parent always comes before its children.
pub struct Registry {
mut:
	order []string
	by_id map[string]Advancement
}

// register adds an advancement, returning false when the id is taken or its
// parent is not registered yet.
pub fn (mut r Registry) register(a Advancement) bool {
	if a.id == '' || a.id in r.by_id || (a.parent != '' && a.parent !in r.by_id) {
		return false
	}
	r.by_id[a.id] = a
	r.order << a.id
	return true
}

pub fn (r &Registry) get(id string) ?Advancement {
	return r.by_id[id] or { return none }
}

pub fn (r &Registry) all() []Advancement {
	return r.order.map(r.by_id[it] or { Advancement{} })
}

// process_registry is the one advancement registry for the whole program.
// Register custom trees before calling server.new().
const process_registry = &Registry{}

fn init() {
	mut r := process_registry
	register_defaults(mut r)
}

pub fn register(a Advancement) bool {
	mut r := process_registry
	return r.register(a)
}

pub fn get(id string) ?Advancement {
	return process_registry.get(id)
}

pub fn all() []Advancement {
	return process_registry.all()
}

fn register_defaults(mut r Registry) {
	r.register(Advancement{
		id:          'minecraft:story/root'
		title:       'Minecraft'
		description: 'The heart and story of the game'
		criteria:    {
			'crafting_table': Criterion{.item_crafted, 'minecraft:crafting_table'}
		}
	})
	r.register(Advancement{
		id:          'minecraft:story/mine_stone'
		parent:      'minecraft:story/root'
		title:       'Stone Age'
		description: 'Mine Stone with your new Pickaxe'
		criteria:    {
			'stone': Criterion{.block_broken, 'minecraft:stone'}
		}
	})
	r.register(Advancement{
		id:          'minecraft:story/upgrade_tools'
		parent:      'minecraft:story/mine_stone'
		title:       'Getting an Upgrade'
		description: 'Construct a better Pickaxe'
		criteria:    {
			'stone_pickaxe': Criterion{.item_crafted, 'minecraft:stone_pickaxe'}
		}
	})
	r.register(Advancement{
		id:          'minecraft:story/smelt_iron'
		parent:      'minecraft:story/upgrade_tools'
		title:       'Acquire Hardware'
		description: 'Make an Iron Pickaxe'
		criteria:    {
			'iron_pickaxe': Criterion{.item_crafted, 'minecraft:iron_pickaxe'}
		}
	})
	r.register(Advancement{
		id:                'minecraft:adventure/kill_a_mob'
		title:             'Monster Hunter'
		description:       'Kill any hostile monster'
		criteria:          {
			'zombie': Criterion{.mob_killed, 'minecraft:zombie'}
		}
		reward_experience: 5
	})
	r.register(Advancement{
		id:          'minecraft:husbandry/plant_seed'
		title:       'A Seedy Place'
		description: 'Plant a seed and watch it grow'
		criteria:    {
			'wheat': Criterion{.block_placed, 'minecraft:wheat'}
		}
	})
}
