module world

import os
import json2

pub struct Metadata {
pub:
	clock     i64
	ticks     i64
	rules     GameRules
	weather   Weather
	remaining int
	seed      u64
}

pub fn read_metadata(path string) !Metadata {
	data := json2.decode[Metadata](os.read_file(path)!)!
	if data.clock < 0 || data.ticks < 0 || data.remaining < 0 || data.rules.random_tick_speed < 0 {
		return error('Invalid world settings in ${path}')
	}
	return data
}

fn (wr &Runtime) write_metadata() ! {
	if wr.metadata_path == '' { return }
	data := Metadata{wr.time, wr.current_tick, wr.rules, wr.weather, wr.weather_ticks, wr.weather_seed}
	os.mkdir_all(os.dir(wr.metadata_path))!
	tmp := wr.metadata_path + '.tmp'
	os.write_file(tmp, json2.encode(data))!
	os.rename(tmp, wr.metadata_path)!
}
