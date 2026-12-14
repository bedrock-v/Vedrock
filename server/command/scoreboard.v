module command

import strconv
import server.scoreboard
import server.world

fn score(mut tx world.Tx, args []string) !string {
	mut r := tx.scoreboard()
	if args.len < 3 { return error('Expected scoreboard action') }
	op := args[1] + ' ' + args[2]
	if op == 'objectives list' { return r.objectives().map(it.name).join(', ') }
	if op == 'teams list' {
		if args.len > 3 { return r.team_members(args[3]).join(', ') }
		return r.teams().map(it.name).join(', ')
	}
	name := args[3] or { return error('Missing name') }
	target := args[4] or { '' }
	match op {
		'objectives add' {
			title := if args.len > 5 { args[5..].join(' ') } else { name }
			if !r.add_objective(scoreboard.Objective{ name: name, display_name: title }) {
				return error('Duplicate objective')
			}
		}
		'objectives remove' { r.remove_objective(name) or { return error('Unknown objective') } }
		'objectives setdisplay' {
			slot := scoreboard.display_slot_from_name(name) or { return error('Unknown display slot') }
			if !r.set_display(slot, target) { return error('Unknown objective') }
		}
		'players set', 'players add', 'players remove' {
			if args.len != 6 { return error('Expected player, objective and value') }
			value := int(strconv.parse_int(args[5], 10, 32)!)
			if op == 'players set' {
				if !r.set_score(target, name, value) { return error('Unknown objective') }
			} else {
				r.add_score(target, name, if op == 'players add' { value } else { -value }) or { return error('Unknown objective') }
			}
		}
		'players reset' { r.reset_score(target, name) }
		'teams add' {
			if !r.add_team(scoreboard.Team{ name: name }) { return error('Duplicate team') }
		}
		'teams remove' { r.remove_team(name) or { return error('Unknown team') } }
		'teams join' {
			if target == '' || !r.join_team(name, target) {
				return error('Expected team and player')
			}
		}
		'teams leave' { r.leave_team(name) or { return error('Not on a team') } }
		'teams option' {
			if args.len < 6 { return error('Expected team, option and value') }
			r.set_team_option(name, target, args[5..].join(' '))!
		}
		else { return error('Unknown scoreboard action') }
	}
	tx.update_board()
	return 'Scoreboard updated'
}
