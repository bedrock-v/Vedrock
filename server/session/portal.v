module session

import math
import bedrock_v.protocol.packets
import bedrock_v.protocol
import server.world
import server.network

pub fn (mut s Session) bind_dimensions(overworld &world.Runtime, nether &world.Runtime) {
	s.dimensions = [overworld, nether]
}

fn (mut pl Player) portal_ready(mut tx world.Tx) bool {
	pos := world.at(pl.position)
	if pl.landing {
		if tx.block(pos, 0) == none { return false }
		if !tx.arrival_portal(pos) {
			if tx.block(world.BlockPos{pos.x - 1, pos.y, pos.z}, 0) == none || tx.block(world.BlockPos{pos.x + 2, pos.y, pos.z}, 0) == none {
				return false
			}
			spawn_pos := tx.spawn()
			pl.position = [f32(spawn_pos.x) + 0.5, f32(spawn_pos.y), f32(spawn_pos.z) + 0.5]!
			pl.correct_position(tx.current_tick())
		}
		pl.landing = false
		pl.portal_since = -2
		return false
	}
	if !tx.portal(pos) {
		pl.portal_since = -1
		return false
	}
	if pl.portal_since == -2 || pl.waiting_dimension || pl.riding != 0 { return false }
	if pl.portal_since < 0 { pl.portal_since = tx.current_tick() }
	return pl.game_type == .creative || tx.current_tick() - pl.portal_since >= 80
}

fn (mut s Session) change_dimension(view ChunkView) ! {
	s.switch_lock.lock()
	defer { s.switch_lock.unlock() }
	next := 1 - s.dimension
	mut dest := [f32(math.floor(view.position[0] / 8)) + 0.5, f32(64),
		f32(math.floor(view.position[2] / 8)) + 0.5]!
	if next == 1 {
		s.return_pos = view.position
	} else {
		dest = [view.position[0] * 8, f32(70), view.position[2] * 8]!
		if home := s.return_pos {
			if math.abs(home[0] - dest[0]) < 24 && math.abs(home[2] - dest[2]) < 24 { dest = home }
		}
	}
	mut loader := s.loader
	world.call_ref[Player, bool](s.player, 'portal.leave', fn [mut loader] (mut tx world.Tx, e &Player) !bool {
		loader.close(mut tx)
		return true
	})!
	world.transfer_ref[Player](s.player, s.dimensions[next])!
	s.dimension = next
	s.loader = world.new_loader(view.radius)
	s.last_sync = none
	world.call_ref[Player, bool](s.player, 'portal.arrive', fn [dest] (mut tx world.Tx, e &Player) !bool {
		mut pl := unsafe { e }
		pl.position = dest
		pl.window = none
		pl.visible.clear()
		pl.replies.clear()
		pl.displays.clear()
		pl.board_revision = max_u64
		pl.waiting_dimension = true
		pl.landing = true
		pl.hurt_until = tx.current_tick() + 60
		pl.last_hit = tx.current_tick()
		return true
	})!
	s.transport.write_batch([protocol.Packet(&packets.ChangeDimensionPacket{
		dimension_id: next
		position:     [dest[0], dest[1] + network.eye_height, dest[2]]!
	})])!
}
