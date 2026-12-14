module world

// day_length is how many ticks one day lasts.
pub const day_length = i64(24000)

// time is the time of day in ticks since the world began. It runs one tick
// per world tick and the day it is on is time / day_length.
pub fn (tx &Tx) time() i64 {
	tx.ensure_live()
	return tx.world.time
}

// Viewers pick up explicit clock changes on their next session tick.
pub fn (mut tx Tx) set_time(time i64) ! {
	tx.ensure_live()
	if time < 0 {
		return error('the time can not be negative: ${time}')
	}
	tx.world.time = time
	tx.world.time_changes++
}

// time_changes counts the times set_time was called, so a viewer can tell the
// clock being set from it running.
pub fn (tx &Tx) time_changes() u64 {
	tx.ensure_live()
	return tx.world.time_changes
}

pub struct GameRules {
pub:
	daylight_cycle bool = true
	weather_cycle  bool = true
}

pub fn (tx &Tx) game_rules() GameRules {
	tx.ensure_live()
	return tx.world.rules
}

pub fn (mut tx Tx) set_game_rules(rules GameRules) {
	tx.ensure_live()
	tx.world.rules = rules
}

pub struct Environment {
pub:
	rules        GameRules
	weather      Weather
	time         i64
	tick         i64
	time_changes u64
}

pub fn (tx &Tx) environment() Environment {
	return Environment{
		rules:        tx.game_rules()
		weather:      tx.weather()
		time:         tx.time()
		tick:         tx.current_tick()
		time_changes: tx.time_changes()
	}
}
