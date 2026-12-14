module session

import bedrock_v.protocol
import bedrock_v.protocol.enums
import bedrock_v.protocol.packets
import bedrock_v.protocol.types
import server.world

fn (mut s Session) sync_environment(env world.Environment, mut out []protocol.Packet) {
	mut rules_changed := true
	mut weather_changed := true
	if last := s.last_sync {
		weather_changed = last.weather != env.weather
		rules_changed = last.rules != env.rules
		if !weather_changed && !rules_changed && last.time_changes == env.time_changes && env.tick >= last.tick && env.tick - last.tick < 200 {
			return
		}
	}
	if rules_changed {
		mut list := []types.GameRuleChanged{}
		for name, value in env.rules.values() {
			mut entry := types.GameRuleChanged{ rule_name: name }
			match value {
				bool { entry.rule_type = types.GameRuleBool{ value: value } }
				int { entry.rule_type = types.GameRuleInt{ value: value } }
			}
			list << entry
		}
		out << &packets.GameRulesChangedPacket{
			rules_data: types.GameRulesChangedPacketData{
				rules_list: list
			}
		}
	}
	if weather_changed {
		rain := env.weather != .clear
		thunder := env.weather == .thunder
		out << &packets.LevelEventPacket{
			event_id: i32(if rain {
				enums.LevelEvent.start_raining
			} else {
				enums.LevelEvent.stop_raining
			})
			data:     if rain { 50000 } else { 0 }
		}
		out << &packets.LevelEventPacket{
			event_id: i32(if thunder {
				enums.LevelEvent.start_thunderstorm
			} else {
				enums.LevelEvent.stop_thunderstorm
			})
			data:     if thunder { 50000 } else { 0 }
		}
	}
	out << &packets.SetTimePacket{
		time: i32(env.time % world.day_length)
	}
	s.last_sync = env
}
