module session

import math
import sync
import sync.stdatomic
import time
import bedrock_v.protocol
import bedrock_v.protocol.packets
import bedrock_v.protocol.types
import bedrock_v.protocol.enums
import server.network
import server.command
import server.item
import server.advancement
import server.world

// Transport is one client's connection, framed into packets. A session reads
// and writes packets through it and knows nothing about how they travel.
pub interface Transport {
mut:
	read() !protocol.Packet
	// write_batch sends packets in order as one message.
	write_batch(ps []protocol.Packet) !
	// buffered_amount is how many bytes written have not gone out yet.
	buffered_amount() u64
	close()
}

// chunks_per_tick is the most chunks sent to one client each tick.
const chunks_per_tick = 4

// max_buffered is how many bytes may wait to go out to a client before
// it is dropped.
const max_buffered = u64(8 * 1024 * 1024)

// Player is the entity a session controls. Like any entity, it belongs to a
// world and is reached through that world's transaction.
pub struct Player {
	id_   u64
	name_ string
mut:
	visible           map[u64][3]f32
	riding            u64
	last_hit          i64 = -10
	mining_since      i64 = -1
	mining_pos        world.BlockPos
	portal_since      i64 = -1
	waiting_dimension bool
	landing           bool
	advancements      advancement.Progress
	replies           []protocol.Packet
	board_revision    u64
	displays          []string
	inventory         []item.Stack = []item.Stack{len: window_start}
	health            f32          = 20
	hurt_until        i64
	window            ?world.BlockPos
	ender             &world.Container = &world.Container{ kind: 'ender_chest', slots: []item.Stack{len: 27} }
	table             &world.Container = &world.Container{ kind: 'enchanting_table', slots: []item.Stack{len: 2} }
	enchant_seed      u32
	window_revision   u64
	progress          [3]int
	experience        f32
	last_move         i64
	horizontal_credit f32 = 2
	vertical_credit   f32 = 2
	level             int
pub mut:
	operator  bool
	game_type enums.GameType = .creative
	// position is where the player's feet are.
	position [3]f32
	// rotation is the pitch and the yaw.
	rotation [2]f32
	// moves counts the movement packets handled so far.
	moves int
}

// new_player builds the entity for a client that has logged in. Put it in a
// world with Tx.add before anything can reach it.
pub fn new_player(id u64, name string) &Player {
	return &Player{
		id_:   id
		name_: name
	}
}

pub fn (p &Player) id() u64 {
	return p.id_
}

// name is what the player logged in as.
pub fn (p &Player) name() string {
	return p.name_
}

// Session runs one client: it reads that client's packets and handles them on
// the world its player is in and every tick sends it the chunks it is due.
//
// Two threads share it. The one calling run reads and handles packets. The
// other ticks and is the only one that writes to the client.
pub struct Session {
mut:
	transport Transport
	handle    &world.Handle
	player    world.Ref[Player]
	// loader is what the player sees of its world. It is only touched inside
	// a transaction on that world.
	loader      &world.Loader
	dimensions  []&world.Runtime
	dimension   int
	switch_lock &sync.Mutex = sync.new_mutex()
	return_pos  ?[3]f32
	last_sync   ?world.Environment
	stopped     &stdatomic.AtomicVal[bool] = stdatomic.new_atomic[bool](false)
}

// ChunkView is what a tick found to send.
struct ChunkView {
	travel      bool
	replies     []protocol.Packet
	environment world.Environment
	position    [3]f32
	radius      int
	// radius_changed is set when the client has to be told its new radius.
	radius_changed bool
	// moved is set when the player is in another chunk than last tick.
	moved  bool
	chunks []world.LoadedChunk
	// blocks changed in chunks the client already has. They go out after
	// chunks which may be the ones they change.
	blocks []world.BlockUpdate
}

// new_session builds a session for a player that is already in a world and was
// given radius chunks of view when it spawned.
pub fn new_session(mut t Transport, h &world.Handle, radius int) &Session {
	return &Session{
		transport: t
		handle:    h
		player:    world.ref[Player](h)
		loader:    world.new_loader(radius)
	}
}

// run reads and handles packets until the transport runs out of them. Each
// packet is handled before the next is read, which keeps them in the order the
// client sent them. The chunks the player sees are let go when it returns.
pub fn (mut s Session) run() {
	ticker := spawn s.tick_loop()
	for {
		p := s.transport.read() or { break }
		s.handle_packet(p) or { continue }
	}
	s.stopped.store(true)
	ticker.wait()
	mut loader := s.loader
	world.call_ref[Player, bool](s.player, 'session.close', fn [mut loader] (mut tx world.Tx, e &Player) !bool {
		loader.close(mut tx)
		return true
	}) or {}
}

// tick_loop sends the player its chunks every tick until the session stops. A
// client that can't be sent to is dropped which ends the read run is on.
fn (mut s Session) tick_loop() {
	for !s.stopped.load() {
		time.sleep(world.tick_interval)
		s.send_chunks() or {
			// TODO : again logger thing! (I'm stating them, so it will be easy to search & replace with logger one)
			eprintln('vedrock: dropping player ${s.handle.id()}: ${err}')
			s.transport.close()
			return
		}
	}
}

// send_chunks moves the player's loader to where the player is and sends what
// that brought into view, a few chunks at a time.
fn (mut s Session) send_chunks() ! {
	mut loader := s.loader
	view := world.call_ref[Player, ChunkView](s.player, 'session.chunks', fn [mut loader] (mut tx world.Tx, e &Player) !ChunkView {
		moved := loader.move(mut tx, e.position[0], e.position[2])
		changed := if _ := loader.take_radius_change() { true } else { false }
		chunks := loader.load(mut tx, chunks_per_tick)
		mut player := unsafe { e }
		travel := player.portal_ready(mut tx)
		player.sync_window(mut tx)
		player.sync_board(tx)
		player.sync_mobs(tx, loader.radius())
		replies := player.replies.clone()
		player.replies.clear()
		return ChunkView{
			travel:         travel
			replies:        replies
			environment:    tx.environment()
			position:       e.position
			radius:         loader.radius()
			radius_changed: changed
			moved:          moved
			chunks:         chunks
			blocks:         loader.take_block_updates(tx)
		}
	})!
	if view.travel && s.dimensions.len == 2 {
		s.change_dimension(view)!
		return
	}
	mut out := []protocol.Packet{cap: 2 + view.chunks.len + view.blocks.len}
	s.sync_environment(view.environment, mut out)
	out << view.replies
	if view.radius_changed {
		out << &packets.ChunkRadiusUpdatedPacket{
			chunk_radius: view.radius
		}
	}
	if view.moved || view.radius_changed {
		out << &packets.NetworkChunkPublisherUpdatePacket{
			new_view_position: types.BlockPos{
				x: i32(view.position[0])
				y: i32(view.position[1])
				z: i32(view.position[2])
			}
			new_view_radius:   u32(view.radius * 16)
		}
	}
	for c in view.chunks {
		out << &packets.LevelChunkPacket{
			dimension_id:          s.dimension
			chunk_position:        types.ChunkPos{
				x: i32(c.pos.x)
				z: i32(c.pos.z)
			}
			sub_chunk_count:       u32(c.sub_chunks)
			serialized_chunk_data: c.encoded
		}
	}
	for b in view.blocks {
		out << &packets.UpdateBlockPacket{
			block_position:   types.NetworkBlockPosition{
				x: i32(b.pos.x)
				y: i32(b.pos.y)
				z: i32(b.pos.z)
			}
			block_runtime_id: b.hash
			flags:            update_block_network
			layer:            u32(b.layer)
		}
	}
	if out.len > 0 {
		s.transport.write_batch(out)!
	}
	buffered := s.transport.buffered_amount()
	if buffered > max_buffered {
		return error('it is not reading: ${buffered} bytes are waiting to go out')
	}
}

// handle_packet runs a packet inside a transaction on the world holding the
// player and waits for it.
//
// Chat, commands and forms act on players in other worlds, which needs a
// transaction on each of those worlds. They are handled elsewhere.
fn (mut s Session) handle_packet(p protocol.Packet) ! {
	s.switch_lock.lock()
	defer { s.switch_lock.unlock() }
	mut loader := s.loader
	world.call_ref[Player, bool](s.player, 'session.packet', fn [p, mut loader] (mut tx world.Tx, e &Player) !bool {
		mut pl := unsafe { e }
		dispatch(mut tx, mut pl, mut loader, p)!
		return true
	})!
}

// dispatch hands a packet to its handler. It runs on the world's thread, inside
// the transaction it is given.
fn dispatch(mut tx world.Tx, mut pl Player, mut loader world.Loader, p protocol.Packet) ! {
	if p is packets.PlayerActionPacket && p.action == .change_dimension_ack {
		if pl.waiting_dimension {
			pl.waiting_dimension = false
			pl.replies << &packets.PlayStatusPacket{ status: .player_spawn }
		}
		return
	}
	if pl.waiting_dimension || pl.landing { return }
	if pl.replies.len > 64 {
		return error('Client is sending too many requests')
	}
	if p is packets.ContainerClosePacket {
		if p.container_id == .first {
			pl.close_window(false)
		}
		return
	}
	if p is packets.PlayerActionPacket {
		b := p.block_position
		pl.mine_action(tx, p.action, world.BlockPos{b.x, b.y, b.z})
		return
	}
	if p is packets.InventoryTransactionPacket {
		data := p.data
		if data is types.UseItemOnEntityTransactionData {
			pl.interact_mob(mut tx, data)
		}
		if data is types.UseItemTransactionData {
			pl.use_item(mut tx, data.action_type, data.slot, data.position, data.face)
		}
		return
	}
	if p is packets.ItemStackRequestPacket {
		for request in p.requests {
			if pl.replies.len > 64 { break }
			pl.request(mut tx, request.client_request_id, request.actions)
		}
		return
	}
	if p is packets.CommandRequestPacket {
		if pl.replies.len >= 16 || p.command.len > 4096 {
			return error('Command limit exceeded')
		}
		mut success := u32(1)
		message := command.execute(mut tx, p.command, pl.operator) or {
			success = 0
			err.msg()
		}
		pl.replies << &packets.CommandOutputPacket{
			origin_data:     p.command_origin
			output_type:     .all_output
			success_count:   success
			output_messages: [packets.OutputMessagesEntry{ message_id: message, raw_message: message }]
		}
		return
	}
	if p is packets.PlayerAuthInputPacket {
		if actions := p.player_block_actions {
			for a in actions {
				b := a.position
				pl.mine_action(tx, a.action_type, world.BlockPos{b.x, b.y, b.z})
			}
		}
		if use := p.item_use_transaction {
			pl.use_item(mut tx, use.action_type, use.slot, use.position, use.face)
		}
		if request := p.item_stack_request {
			pl.request(mut tx, request.client_request_id, request.actions)
		}
		if pl.riding != 0 && pl.steer(mut tx, p) { return }
		candidate := [
			coordinate_or(p.player_position[0], pl.position[0]),
			coordinate_or(p.player_position[1] - network.eye_height, pl.position[1]),
			coordinate_or(p.player_position[2], pl.position[2]),
		]!
		if !pl.accept_position(candidate, time.now().unix_milli()) {
			pl.correct_position(tx.current_tick())
			return
		}
		pl.position = candidate
		pl.rotation = [
			finite_or(p.player_rotation[0], pl.rotation[0]),
			finite_or(p.player_rotation[1], pl.rotation[1]),
		]!
		pl.moves++
		return
	}
	if p is packets.InteractPacket && p.action == .stop_riding {
		pl.dismount(mut tx)
		return
	}
	if p is packets.RequestChunkRadiusPacket {
		loader.change_radius(mut tx, network.chunk_radius(int(p.chunk_radius)))
		return
	}
	return error('no handler for ${p.name()} in world "${tx.world_name()}"')
}

// update_block_network is the UpdateBlock flag that tells the client to show
// the block; the others are for the server's own neighbour updates.
const update_block_network = u32(2)

// max_coordinate bounds a position the client sends in blocks.
const max_coordinate = f32(30_000_000)

// coordinate_or is a position the client sent, held to max_coordinate, or
// fallback when it is NaN or infinite.
fn coordinate_or(v f32, fallback f32) f32 {
	c := finite_or(v, fallback)
	if c > max_coordinate {
		return max_coordinate
	}
	if c < -max_coordinate {
		return -max_coordinate
	}
	return c
}

// finite_or is v or fallback when v is NaN or infinite.
fn finite_or(v f32, fallback f32) f32 {
	if math.is_nan(f64(v)) || math.is_inf(f64(v), 0) {
		return fallback
	}
	return v
}
