module scoreboard

// NameTagVisibility decides who sees a team member's name tag.
pub enum NameTagVisibility {
	always
	never
	hide_for_other_teams
	hide_for_own_team
}

// name is the vanilla option value, which is also what a command takes.
pub fn (v NameTagVisibility) name() string {
	return match v {
		.always { 'always' }
		.never { 'never' }
		.hide_for_other_teams { 'hideForOtherTeams' }
		.hide_for_own_team { 'hideForOwnTeam' }
	}
}

pub fn name_tag_visibility_from_name(name string) ?NameTagVisibility {
	return match name.to_lower() {
		'always' { NameTagVisibility.always }
		'never' { NameTagVisibility.never }
		'hideforotherteams' { NameTagVisibility.hide_for_other_teams }
		'hideforownteam' { NameTagVisibility.hide_for_own_team }
		else { none }
	}
}

// CollisionRule is stored for API users. Bedrock players never push each
// other, so nothing on the server enforces it.
pub enum CollisionRule {
	always
	never
	push_other_teams
	push_own_team
}

pub fn (c CollisionRule) name() string {
	return match c {
		.always { 'always' }
		.never { 'never' }
		.push_other_teams { 'pushOtherTeams' }
		.push_own_team { 'pushOwnTeam' }
	}
}

pub fn collision_rule_from_name(name string) ?CollisionRule {
	return match name.to_lower() {
		'always' { CollisionRule.always }
		'never' { CollisionRule.never }
		'pushotherteams' { CollisionRule.push_other_teams }
		'pushownteam' { CollisionRule.push_own_team }
		else { none }
	}
}

const team_colors = {
	'black':        '§0'
	'dark_blue':    '§1'
	'dark_green':   '§2'
	'dark_aqua':    '§3'
	'dark_red':     '§4'
	'dark_purple':  '§5'
	'gold':         '§6'
	'gray':         '§7'
	'dark_gray':    '§8'
	'blue':         '§9'
	'green':        '§a'
	'aqua':         '§b'
	'red':          '§c'
	'light_purple': '§d'
	'yellow':       '§e'
	'white':        '§f'
	'reset':        ''
}

// team_color_code resolves a vanilla colour name to its format code. reset
// resolves to an empty code, which means no colour.
pub fn team_color_code(name string) ?string {
	return team_colors[name.to_lower()] or { return none }
}

// Team groups entries under one colour, prefix and suffix and decides whether
// its members can hurt each other and who sees their name tags.
pub struct Team {
pub mut:
	name                string
	display_name        string
	color               string
	prefix              string
	suffix              string
	friendly_fire       bool = true
	name_tag_visibility NameTagVisibility
	collision_rule      CollisionRule
}

pub fn (t Team) display_title() string {
	if t.display_name == '' {
		return t.name
	}
	return t.display_name
}

// decorate is how a member's name reads with this team's colour and affixes.
pub fn (t Team) decorate(name string) string {
	if t.color == '' {
		return '${t.prefix}${name}${t.suffix}'
	}
	return '${t.prefix}${t.color}${name}§r${t.suffix}'
}

// TeamNotFound is returned when an option names a team that does not exist.
pub struct TeamNotFound {
	Error
}

// InvalidTeamOption is returned for an unknown option or a value it does not
// take.
pub struct InvalidTeamOption {
	Error
}

// set_option applies one vanilla team option by name.
pub fn (mut t Team) set_option(option string, value string) ! {
	match option.to_lower() {
		'color' {
			t.color = team_color_code(value) or { return InvalidTeamOption{} }
		}
		'friendlyfire' {
			t.friendly_fire = match value.to_lower() {
				'true' { true }
				'false' { false }
				else { return InvalidTeamOption{} }
			}
		}
		'nametagvisibility' {
			t.name_tag_visibility = name_tag_visibility_from_name(value) or {
				return InvalidTeamOption{}
			}
		}
		'collisionrule' {
			t.collision_rule = collision_rule_from_name(value) or {
				return InvalidTeamOption{}
			}
		}
		'prefix' {
			t.prefix = value
		}
		'suffix' {
			t.suffix = value
		}
		'displayname' {
			t.display_name = value
		}
		else {
			return InvalidTeamOption{}
		}
	}
}
