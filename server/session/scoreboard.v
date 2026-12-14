module session

import bedrock_v.protocol.packets
import bedrock_v.protocol.types
import server.scoreboard
import server.world

fn (mut pl Player) sync_board(tx &world.Tx) {
	if pl.board_revision == tx.board_revision() { return }
	pl.board_revision = tx.board_revision()
	r := tx.scoreboard()
	for name in pl.displays {
		pl.replies << &packets.RemoveObjectivePacket{ objective_name: name }
	}
	pl.displays.clear()
	mut scores := []packets.ScorePacketEntry{}
	for slot in scoreboard.all_display_slots {
		name := r.display(slot) or { continue }
		objective := r.objective(name) or { continue }
		pl.replies << &packets.SetDisplayObjectivePacket{
			display_slot_name:      slot.wire_name()
			objective_name:         name
			objective_display_name: objective.display_title()
			criteria_name:          'dummy'
		}
		if name in pl.displays { continue }
		pl.displays << name
		for entry, value in r.scores(name) {
			id := r.entry_id(entry) or { continue }
			scores << packets.ScoreEntryChangeFakePlayer{
				scoreboard_id:    types.ScoreboardId{ id: id }
				objective_name:   name
				score_value:      value
				fake_player_name: entry
			}
		}
	}
	if scores.len > 0 {
		pl.replies << &packets.SetScorePacket{ score_info: scores }
	}
}
