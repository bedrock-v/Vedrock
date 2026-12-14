module session

import bedrock_v.protocol
import bedrock_v.protocol.packets
import bedrock_v.protocol.types
import server.world

fn (mut s Session) sync_environment(env world.Environment, mut out []protocol.Packet) {
	mut rules_changed := true
	if last := s.last_sync {
		rules_changed = last.rules != env.rules
		if !rules_changed && last.time_changes == env.time_changes && env.tick >= last.tick && env.tick - last.tick < 200 {
			return
		}
	}
	if rules_changed {
		out << &packets.GameRulesChangedPacket{
			rules_data: types.GameRulesChangedPacketData{
				rules_list: [
					types.GameRuleChanged{
						rule_name: 'dodaylightcycle'
						rule_type: types.GameRuleBool{value: env.rules.daylight_cycle}
					},
					types.GameRuleChanged{
						rule_name: 'doweathercycle'
						rule_type: types.GameRuleBool{value: env.rules.weather_cycle}
					},
				]
			}
		}
	}
	out << &packets.SetTimePacket{
		time: i32(env.time % world.day_length)
	}
	s.last_sync = env
}
