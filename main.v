module main

import os
import toml
import server.network.rcon
import time
import sync.stdatomic
import server
import server.network

fn main() {
	mut remote := ?rcon.Config(none)
	mut query := ''
	mut metadata := ''
	mut progress := ''
	if os.exists('vedrock.toml') {
		cfg := toml.parse_file('vedrock.toml') or {
			eprintln('vedrock: invalid vedrock.toml')
			exit(1)
		}
		if address := cfg.value_opt('rcon.address') {
			password := cfg.value_opt('rcon.password') or {
				eprintln('vedrock: rcon.password is required')
				exit(1)
			}
			if address !is string || password !is string || address.string().trim_space() == '' || password.string().trim_space() == '' {
				eprintln('vedrock: rcon.address and rcon.password must be nonempty strings')
				exit(1)
			}
			remote = rcon.Config{ address: address.string(), password: password.string() }
		}
		if address := cfg.value_opt('query.address') { query = address.string() }
		if path := cfg.value_opt('world.metadata_path') { metadata = path.string() }
		if path := cfg.value_opt('player.progress_directory') { progress = path.string() }
	}
	mut srv := server.new(
		rcon:               remote
		query_address:      query
		metadata_path:      metadata
		progress_directory: progress
		listeners:          [network.nethernet(network.NetherNetConfig{}),
			network.lan(network.LanConfig{})]
		login:              network.LoginConfig{
			allow_unverified: true
		}
	) or {
		eprintln('vedrock: ${err}')
		exit(1)
	}
	mut interrupted := stdatomic.new_atomic[bool](false)
	os.signal_opt(.int, fn [mut interrupted] (_ os.Signal) {
		interrupted.store(true)
	}) or { eprintln('vedrock: Ctrl+C will not shut down cleanly: ${err}') }
	spawn fn [mut srv, mut interrupted] () {
		for !interrupted.load() {
			time.sleep(50 * time.millisecond)
		}
		srv.close()
	}()
	srv.run()
}
