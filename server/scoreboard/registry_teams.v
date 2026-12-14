module scoreboard

// add_team registers a team, reporting false when one already goes by that
// name.
pub fn (mut r Registry) add_team(team Team) bool {
	r.mutex.lock()
	defer {
		r.mutex.unlock()
	}
	if team.name == '' || team.name in r.teams {
		return false
	}
	r.teams[team.name] = team
	return true
}

// remove_team drops a team and returns the members it had, whose name tags no
// longer carry it. none means there was no such team.
pub fn (mut r Registry) remove_team(name string) ?[]string {
	r.mutex.lock()
	defer {
		r.mutex.unlock()
	}
	if name !in r.teams {
		return none
	}
	r.teams.delete(name)
	members := r.members_locked(name)
	for member in members {
		r.memberships.delete(member)
	}
	return members
}

pub fn (r &Registry) team(name string) ?Team {
	mut m := r.mutex
	m.lock()
	defer {
		m.unlock()
	}
	return r.teams[name] or { return none }
}

pub fn (r &Registry) teams() []Team {
	mut m := r.mutex
	m.lock()
	defer {
		m.unlock()
	}
	mut out := []Team{cap: r.teams.len}
	for _, team in r.teams {
		out << team
	}
	return out
}

pub fn (r &Registry) team_members(name string) []string {
	mut m := r.mutex
	m.lock()
	defer {
		m.unlock()
	}
	return r.members_locked(name)
}

// members_locked must be called with the lock held.
fn (r &Registry) members_locked(name string) []string {
	mut out := []string{}
	for entry, team in r.memberships {
		if team == name {
			out << entry
		}
	}
	out.sort()
	return out
}

// join_team puts an entry on a team, taking it off whichever team it was on.
pub fn (mut r Registry) join_team(name string, entry string) bool {
	r.mutex.lock()
	defer {
		r.mutex.unlock()
	}
	if name !in r.teams || entry == '' {
		return false
	}
	r.memberships[entry] = name
	return true
}

// leave_team takes an entry off its team and returns the team it left.
pub fn (mut r Registry) leave_team(entry string) ?string {
	r.mutex.lock()
	defer {
		r.mutex.unlock()
	}
	name := r.memberships[entry] or { return none }
	r.memberships.delete(entry)
	return name
}

pub fn (r &Registry) team_of(entry string) ?Team {
	mut m := r.mutex
	m.lock()
	defer {
		m.unlock()
	}
	return r.team_of_locked(entry)
}

fn (r &Registry) team_of_locked(entry string) ?Team {
	name := r.memberships[entry] or { return none }
	return r.teams[name] or { return none }
}

// set_team_option changes one option of a team. The error is TeamNotFound or
// InvalidTeamOption.
pub fn (mut r Registry) set_team_option(name string, option string, value string) ! {
	r.mutex.lock()
	defer {
		r.mutex.unlock()
	}
	mut team := r.teams[name] or { return TeamNotFound{} }
	team.set_option(option, value)!
	r.teams[name] = team
}

// can_hurt is false only when both entries are on the same team and that team
// has friendly fire off.
pub fn (r &Registry) can_hurt(attacker string, victim string) bool {
	mut m := r.mutex
	m.lock()
	defer {
		m.unlock()
	}
	team := r.team_of_locked(attacker) or { return true }
	victim_team := r.memberships[victim] or { return true }
	if victim_team != team.name {
		return true
	}
	return team.friendly_fire
}

// name_tag is how target's name tag reads to viewer, or none when its team
// hides it from them.
pub fn (r &Registry) name_tag(viewer string, target string) ?string {
	mut m := r.mutex
	m.lock()
	defer {
		m.unlock()
	}
	team := r.team_of_locked(target) or { return target }
	same_team := (r.memberships[viewer] or { '' }) == team.name
	match team.name_tag_visibility {
		.always {}
		.never {
			return none
		}
		.hide_for_other_teams {
			if !same_team {
				return none
			}
		}
		.hide_for_own_team {
			if same_team {
				return none
			}
		}
	}
	return team.decorate(target)
}
