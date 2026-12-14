module server

import bedrock_v.protocol
import server.network.query

fn (mut s Server) serve_query(mut responder query.Responder) {
	defer {
		s.loops.done()
	}
	responder.serve()
}

fn (mut s Server) status() query.Status {
	s.live_mutex.lock()
	names := s.online.values()
	s.live_mutex.unlock()
	return query.Status{
		motd:        s.cfg.motd
		game_type:   if s.cfg.game_type == .creative { 'CMP' } else { 'SMP' }
		version:     protocol.minecraft_version
		plugins:     'Vedrock'
		map_name:    s.cfg.world_name
		num_players: names.len
		max_players: s.cfg.max_players
		host_port:   int(s.cfg.media_port)
		host_ip:     s.cfg.query_address.all_before_last(':').trim('[]')
		players:     names
	}
}
