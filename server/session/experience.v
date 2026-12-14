module session

import bedrock_v.protocol.packets
import bedrock_v.protocol.types

fn next_level(level int) int {
	if level >= 31 { return 9 * level - 158 }
	if level >= 16 { return 5 * level - 38 }
	return 2 * level + 7
}

fn (mut pl Player) award(points f32) {
	pl.experience += points
	for pl.level < 24791 && pl.experience >= next_level(pl.level) {
		pl.experience -= next_level(pl.level)
		pl.level++
	}
	pl.send_experience()
}

fn (mut pl Player) send_experience() {
	progress := f32(int(pl.experience)) / next_level(pl.level)
	pl.replies << &packets.UpdateAttributesPacket{
		target_runtime_id: types.ActorRuntimeID{ value: pl.id_ }
		attribute_list:    [
			packets.AttributeData{
				attribute_name: 'minecraft:player.level'
				max_value:      24791
				default_max:    24791
				current_value:  f32(pl.level)
			},
			packets.AttributeData{
				attribute_name: 'minecraft:player.experience'
				max_value:      1
				default_max:    1
				current_value:  if progress > 1 { f32(1) } else { progress }
			},
		]
	}
}
