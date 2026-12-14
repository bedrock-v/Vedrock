module scoreboard

fn test_a_team_is_registered_once() {
	mut r := new_registry()
	assert r.add_team(Team{ name: 'red' })
	assert !r.add_team(Team{ name: 'red' })
	assert !r.add_team(Team{ name: '' })
	assert r.teams().len == 1
}

fn test_joining_a_team_leaves_the_old_one() {
	mut r := new_registry()
	r.add_team(Team{ name: 'red' })
	r.add_team(Team{ name: 'blue' })
	assert !r.join_team('missing', 'Alex')
	assert r.join_team('red', 'Alex')
	assert r.join_team('blue', 'Alex')
	assert r.team_members('red').len == 0
	assert r.team_members('blue') == ['Alex']
	assert r.team_of('Alex')?.name == 'blue'
	assert r.leave_team('Alex')? == 'blue'
	if _ := r.team_of('Alex') {
		assert false, 'still on a team after leaving'
	}
}

fn test_removing_a_team_returns_its_members() {
	mut r := new_registry()
	r.add_team(Team{ name: 'red' })
	r.join_team('red', 'Steve')
	r.join_team('red', 'Alex')
	assert r.remove_team('red')? == ['Alex', 'Steve']
	if _ := r.team_of('Alex') {
		assert false, 'membership outlived its team'
	}
	if _ := r.remove_team('red') {
		assert false, 'removed a team twice'
	}
}

fn test_friendly_fire_only_spares_teammates() {
	mut r := new_registry()
	r.add_team(Team{ name: 'red' })
	r.add_team(Team{ name: 'blue' })
	r.join_team('red', 'Alex')
	r.join_team('red', 'Steve')
	r.join_team('blue', 'Notch')
	assert r.can_hurt('Alex', 'Steve')
	r.set_team_option('red', 'friendlyFire', 'false')!
	assert !r.can_hurt('Alex', 'Steve')
	assert r.can_hurt('Alex', 'Notch')
	assert r.can_hurt('Herobrine', 'Alex')
}

fn test_team_options_are_validated() {
	mut r := new_registry()
	r.add_team(Team{ name: 'red' })
	r.set_team_option('red', 'color', 'red')!
	r.set_team_option('red', 'prefix', '[R] ')!
	r.set_team_option('red', 'nametagVisibility', 'hideForOtherTeams')!
	team := r.team('red')?
	assert team.color == '§c'
	assert team.prefix == '[R] '
	assert team.name_tag_visibility == .hide_for_other_teams
	r.set_team_option('missing', 'color', 'red') or { assert err is TeamNotFound }
	r.set_team_option('red', 'color', 'pink') or { assert err is InvalidTeamOption }
	r.set_team_option('red', 'shape', 'round') or { assert err is InvalidTeamOption }
}

fn test_name_tags_follow_the_team_visibility() {
	mut r := new_registry()
	r.add_team(Team{ name: 'red', color: '§c', prefix: '[R] ' })
	r.add_team(Team{ name: 'blue' })
	r.join_team('red', 'Alex')
	r.join_team('red', 'Steve')
	r.join_team('blue', 'Notch')
	assert r.name_tag('Notch', 'Alex')? == '[R] §cAlex§r'
	assert r.name_tag('Alex', 'Notch')? == 'Notch'
	assert r.name_tag('Alex', 'Herobrine')? == 'Herobrine'

	r.set_team_option('red', 'nametagVisibility', 'hideForOtherTeams')!
	assert r.name_tag('Steve', 'Alex')? == '[R] §cAlex§r'
	if _ := r.name_tag('Notch', 'Alex') {
		assert false, 'another team saw a hidden name tag'
	}
	r.set_team_option('red', 'nametagVisibility', 'hideForOwnTeam')!
	if _ := r.name_tag('Steve', 'Alex') {
		assert false, 'a teammate saw a hidden name tag'
	}
	r.set_team_option('red', 'nametagVisibility', 'never')!
	if _ := r.name_tag('Notch', 'Alex') {
		assert false, 'never still showed the name tag'
	}
}
