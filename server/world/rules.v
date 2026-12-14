module world

import strconv

pub struct GameRules {
pub mut:
	daylight_cycle       bool = true
	weather_cycle        bool = true
	do_mob_spawning      bool = true
	do_fire_tick         bool = true
	do_immediate_respawn bool
	do_mob_loot          bool = true
	do_tile_drops        bool = true
	drowning_damage      bool = true
	fall_damage          bool = true
	fire_damage          bool = true
	keep_inventory       bool
	mob_griefing         bool = true
	natural_regeneration bool = true
	pvp                  bool = true
	random_tick_speed    int  = 3
	show_coordinates     bool
	show_death_messages  bool = true
}

pub type Value = bool | int

pub fn (r GameRules) values() map[string]Value {
	mut out := map[string]Value{}
	$for field in GameRules.fields {
		out[rule_name(field.name)] = r.$(field.name)
	}
	return out
}

pub fn (mut r GameRules) set(name string, raw string) ! {
	$for field in GameRules.fields {
		if rule_name(field.name) == name {
			$if field.typ is bool {
				if raw !in ['true', 'false'] {
					return error('Expected true or false for ${name}')
				}
				r.$(field.name) = raw == 'true'
			} $else {
				value := strconv.parse_int(raw, 10, 32) or {
					return error('Expected a nonnegative integer for ${name}')
				}
				if value < 0 {
					return error('Expected a nonnegative integer for ${name}')
				}
				r.$(field.name) = int(value)
			}
			return
		}
	}
	return error('Unknown game rule ${name}')
}

pub fn (v Value) str() string {
	return match v {
		bool { v.str() }
		int { v.str() }
	}
}

fn rule_name(field string) string {
	return match field {
		'daylight_cycle' { 'dodaylightcycle' }
		'weather_cycle' { 'doweathercycle' }
		else { field.replace('_', '') }
	}
}
