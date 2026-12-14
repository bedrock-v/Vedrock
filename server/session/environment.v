module session

import bedrock_v.protocol
import bedrock_v.protocol.packets
import server.world

fn (mut s Session) sync_environment(env world.Environment, mut out []protocol.Packet) {
	if last := s.last_sync {
		if last.time_changes == env.time_changes && env.tick >= last.tick && env.tick - last.tick < 200 {
			return
		}
	}
	out << &packets.SetTimePacket{
		time: i32(env.time % world.day_length)
	}
	s.last_sync = env
}
