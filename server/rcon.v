module server

import server.command
import server.network.rcon
import server.world

fn (mut s Server) serve_rcon(mut listener rcon.Listener) {
	defer {
		s.loops.done()
	}
	listener.serve()
}

pub fn (mut s Server) console(raw string) !string {
	if raw.trim_space().trim_string_left('/').to_lower() == 'list' {
		return s.status().players.join(', ')
	}
	return world.call[string](mut s.overworld, 'server.console', fn [raw] (mut tx world.Tx) !string {
		return command.execute(mut tx, raw, true)!
	})
}

fn (mut s Server) execute(_ string, raw string) string {
	return s.console(raw) or { err.msg() }
}

fn (mut s Server) notice(message string) {
	eprintln('vedrock: ${message}')
}
