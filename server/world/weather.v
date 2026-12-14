module world

pub enum Weather {
	clear
	rain
	thunder
}

pub fn (tx &Tx) weather() Weather {
	tx.ensure_live()
	return tx.world.weather
}

// A duration of zero picks the usual random duration for this weather.
pub fn (mut tx Tx) set_weather(weather Weather, ticks int) ! {
	tx.ensure_live()
	if ticks < 0 {
		return error('weather duration cannot be negative')
	}
	tx.world.weather = weather
	tx.world.weather_ticks = ticks
	if ticks == 0 {
		tx.world.weather_ticks = tx.weather_duration()
	}
}

fn (mut tx Tx) advance_weather() {
	if tx.world.weather_ticks == 0 {
		tx.world.weather_ticks = tx.weather_duration()
	}
	tx.world.weather_ticks--
	if tx.world.weather_ticks > 0 {
		return
	}
	if tx.world.weather == .clear {
		tx.world.weather = if tx.weather_random(5) == 0 { Weather.thunder } else { Weather.rain }
	} else {
		tx.world.weather = .clear
	}
	tx.world.weather_ticks = tx.weather_duration()
}

fn (mut tx Tx) weather_duration() int {
	return match tx.world.weather {
		.clear { 12000 + tx.weather_random(168000) }
		.rain { 12000 + tx.weather_random(12000) }
		.thunder { 3600 + tx.weather_random(12400) }
	}
}

// SplitMix64 keeps the weather sequence independent of other world activity.
fn (mut tx Tx) weather_random(limit u64) int {
	tx.world.weather_seed += 0x9e3779b97f4a7c15
	mut x := tx.world.weather_seed
	x = (x ^ (x >> 30)) * 0xbf58476d1ce4e5b9
	x = (x ^ (x >> 27)) * 0x94d049bb133111eb
	return int((x ^ (x >> 31)) % limit)
}
