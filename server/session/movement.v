module session

import math
import bedrock_v.protocol.packets
import bedrock_v.protocol.types
import server.network

fn (mut pl Player) accept_position(pos [3]f32, now i64) bool {
	if pl.game_type == .spectator { return true }
	mut elapsed := f32(1)
	if pl.last_move != 0 {
		elapsed = math.clamp(f32(now - pl.last_move) / 50, f32(0), f32(20))
	}
	pl.last_move = now
	speed := if pl.game_type == .creative { f32(2) } else { f32(0.8) }
	pl.horizontal_credit = math.min(2 + speed * 20, pl.horizontal_credit + elapsed * speed)
	pl.vertical_credit = math.min(f32(82), pl.vertical_credit + elapsed * 4)
	dx, dz := pos[0] - pl.position[0], pos[2] - pl.position[2]
	horizontal := math.sqrtf(dx * dx + dz * dz)
	vertical := math.abs(pos[1] - pl.position[1])
	if horizontal > pl.horizontal_credit || vertical > pl.vertical_credit { return false }
	pl.horizontal_credit -= horizontal
	pl.vertical_credit -= vertical
	return true
}

fn (mut pl Player) correct_position(tick i64) {
	pl.replies << &packets.MovePlayerPacket{
		player_runtime_id: types.ActorRuntimeID{ value: pl.id_ }
		position:          [pl.position[0], pl.position[1] + network.eye_height, pl.position[2]]!
		rotation:          pl.rotation
		y_head_rotation:   pl.rotation[1]
		position_mode:     .teleport
		teleport_data:     types.MovePlayerTeleportData{}
		tick:              u64(tick)
	}
}
