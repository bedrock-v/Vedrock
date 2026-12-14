module command

import strconv
import server.world
import server.world.block
import server.item

pub interface Recipient {
	world.Entity
	name() string
mut:
	receive(stack item.Stack) !
}

fn identifier(name string) string {
	return if name.contains(':') { name } else { 'minecraft:' + name }
}

fn give(mut tx world.Tx, args []string) !string {
	if args.len !in [3, 4] { return error('Usage: give player item [count]') }
	count := if args.len == 4 { int(strconv.parse_int(args[3], 10, 32)!) } else { 1 }
	for mut entity in tx.entities() {
		if mut entity is Recipient {
			if entity.name().to_lower() == args[1] {
				entity.receive(tx.stack(identifier(args[2]), count)!)!
				return 'Gave ${count} ${args[2]} to ${entity.name()}'
			}
		}
	}
	return error('Player not found')
}

fn set_block(mut tx world.Tx, args []string) !string {
	if args.len != 5 { return error('Usage: setblock x y z block') }
	pos := world.BlockPos{
		x: int(strconv.parse_int(args[1], 10, 32)!)
		y: int(strconv.parse_int(args[2], 10, 32)!)
		z: int(strconv.parse_int(args[3], 10, 32)!)
	}
	id := block.vanilla().first(identifier(args[4])) or { return error('Unknown block') }
	tx.set_block(pos, 0, id)!
	return 'Block set'
}

pub fn execute(mut tx world.Tx, raw string, operator bool) !string {
	args := raw.trim_space().trim_string_left('/').to_lower().fields()
	if args.len == 0 || args[0] == 'help' {
		return 'help, time, weather, gamerule, give, setblock, scoreboard, summon'
	}
	if !operator {
		return error('Operator permission required')
	}
	return match args[0] {
		'summon' {
			if args.len != 5 { return error('Usage: summon entity x y z') }
			pos := world.BlockPos{
				x: int(strconv.parse_int(args[2], 10, 32)!)
				y: int(strconv.parse_int(args[3], 10, 32)!)
				z: int(strconv.parse_int(args[4], 10, 32)!)
			}
			m := tx.summon(args[1], pos)!
			'Summoned ${m.kind.name}'
		}
		'scoreboard' { score(mut tx, args)! }
		'give' { give(mut tx, args)! }
		'setblock' { set_block(mut tx, args)! }
		'time' { clock(mut tx, args)! }
		'weather' { weather(mut tx, args)! }
		'gamerule' { rule(mut tx, args)! }
		else { return error('Unknown command') }
	}
}

fn clock(mut tx world.Tx, args []string) !string {
	if args.len != 3 {
		return error('Usage: time set|add|query value')
	}
	if args[1] == 'query' {
		return match args[2] {
			'daytime' { (tx.time() % world.day_length).str() }
			'gametime' { tx.current_tick().str() }
			'day' { (tx.time() / world.day_length).str() }
			else { return error('Expected daytime, gametime or day') }
		}
	}
	mut value := match args[2] {
		'day' { i64(1000) }
		'noon' { i64(6000) }
		'sunset' { i64(12000) }
		'night' { i64(13000) }
		'midnight' { i64(18000) }
		'sunrise' { i64(23000) }
		else { strconv.parse_int(args[2], 10, 64)! }
	}
	if args[1] == 'add' {
		if value > max_i64 - tx.time() {
			return error('Time out of range')
		}
		value += tx.time()
	} else if args[1] != 'set' {
		return error('Expected set, add or query')
	}
	tx.set_time(value)!
	return tx.time().str()
}

fn weather(mut tx world.Tx, args []string) !string {
	if args.len !in [2, 3] {
		return error('Usage: weather clear|rain|thunder [seconds]')
	}
	if args[1] == 'query' {
		return tx.weather().str()
	}
	kind := match args[1] {
		'clear' { world.Weather.clear }
		'rain' { world.Weather.rain }
		'thunder' { world.Weather.thunder }
		else { return error('Expected clear, rain or thunder') }
	}
	seconds := if args.len == 3 { strconv.parse_int(args[2], 10, 32)! } else { 0 }
	if seconds < 0 || seconds > 1000000 {
		return error('Weather duration out of range')
	}
	tx.set_weather(kind, int(seconds) * 20)!
	return kind.str()
}

fn rule(mut tx world.Tx, args []string) !string {
	if args.len == 1 {
		return 'dodaylightcycle, doweathercycle'
	}
	if args.len > 3 || (args.len == 3 && args[2] !in ['true', 'false']) {
		return error('Usage: gamerule name [true|false]')
	}
	rules := tx.game_rules()
	current := match args[1] {
		'dodaylightcycle' { rules.daylight_cycle }
		'doweathercycle' { rules.weather_cycle }
		else { return error('Unknown game rule') }
	}
	if args.len == 2 {
		return current.str()
	}
	value := args[2] == 'true'
	tx.set_game_rules(world.GameRules{
		daylight_cycle: if args[1] == 'dodaylightcycle' { value } else { rules.daylight_cycle }
		weather_cycle:  if args[1] == 'doweathercycle' { value } else { rules.weather_cycle }
	})
	return value.str()
}
