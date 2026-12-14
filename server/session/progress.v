module session

import os
import json2
import server.advancement

pub fn (mut pl Player) load_progress(path string) ! {
	if os.exists(path) {
		pl.advancements = json2.decode[advancement.Progress](os.read_file(path)!)!
	}
}

pub fn (pl &Player) save_progress(path string) ! {
	os.mkdir_all(os.dir(path))!
	tmp := path + '.tmp'
	os.write_file(tmp, json2.encode(pl.advancements))!
	os.rename(tmp, path)!
}
