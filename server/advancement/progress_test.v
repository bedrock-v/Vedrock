module advancement

fn test_criteria_wait_for_the_parent() {
	mut r := Registry{}
	assert r.register(Advancement{
		id:       'root'
		criteria: {
			'a': Criterion{.item_crafted, 'minecraft:crafting_table'}
		}
	})
	assert r.register(Advancement{
		id:       'child'
		parent:   'root'
		criteria: {
			'b': Criterion{.block_broken, ''}
		}
	})
	assert !r.register(Advancement{
		id:     'orphan'
		parent: 'missing'
	})
	mut p := Progress{}
	assert p.record_in(r, .block_broken, 'minecraft:dirt').len == 0
	finished := p.record_in(r, .item_crafted, 'minecraft:crafting_table')
	assert finished.map(it.id) == ['root', 'child']
	assert p.is_done('child')
}

fn test_requirement_groups_take_any_member() {
	mut r := Registry{}
	r.register(Advancement{
		id:           'any_tool'
		criteria:     {
			'pick':   Criterion{.item_crafted, 'minecraft:wooden_pickaxe'}
			'shovel': Criterion{.item_crafted, 'minecraft:wooden_shovel'}
		}
		requirements: [['pick', 'shovel']]
	})
	mut p := Progress{}
	assert p.record_in(r, .item_crafted, 'minecraft:wooden_shovel').len == 1
}
