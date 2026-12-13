module session

import math
import time
import bedrock_v.protocol
import bedrock_v.protocol.types
import bedrock_v.protocol.model
import bedrock_v.nbt
import server.event
import server.block
import server.world
import server.world.db
import server.internal.logger
import server.worldrt
import server.entity
import server.player
import server.player.playerdb
import bedrock_v.protocol.enums
import bedrock_v.protocol.packets

// The initial spawn stream paces itself so the outbound queue is not filled
// faster than the writer drains it. A radius 8 view is 289 columns, so the
// pause per batch dominates how long the world takes to appear.
const chunk_send_batch_size = 8
const chunk_batch_pace = 10 * time.millisecond

struct ChunkSendTarget {
	x        int
	z        int
	distance int
	order    int
}

// player_key picks the save file identity: xuid, then uuid, then
// display_name. xuid/uuid are only trusted when xbox_authenticated.
// both fields are populated from client-supplied JWT claims regardless
// of whether the chain actually verified, an unauthenticated claim must
// never resolve to the same key a real Xbox authenticated player would get.
fn (mut s NetworkSession) player_key() string {
	if s.player.identity.xbox_authenticated {
		if s.player.identity.xuid != '' {
			return s.player.identity.xuid
		}
		if s.player.identity.uuid != '' {
			return s.player.identity.uuid
		}
	}
	return s.player.identity.display_name
}

fn saved_body_clear(id int) bool {
	return id == world.air.network_id
}

fn saved_floor_solid(id int) bool {
	return id != world.air.network_id && block.liquid_at_id(id) == none
}

fn safe_player_position(gen world.Generator, pos model.Vector3) bool {
	feet_y := int(math.floor(f64(pos.y - player_eye_height)))
	x := int(math.floor(f64(pos.x)))
	z := int(math.floor(f64(pos.z)))
	return saved_floor_solid(gen.block_at(x, feet_y - 1, z))
		&& saved_body_clear(gen.block_at(x, feet_y, z))
		&& saved_body_clear(gen.block_at(x, feet_y + 1, z))
}

fn saved_position_block_at(wld &db.World, gen world.Generator, x int, y int, z int) int {
	if !isnil(wld) {
		if id := wld.block_override(x, y, z) {
			return id
		}
	}
	return gen.block_at(x, y, z)
}

fn safe_player_position_in_world(wld &db.World, gen world.Generator, pos model.Vector3) bool {
	feet_y := int(math.floor(f64(pos.y - player_eye_height)))
	x := int(math.floor(f64(pos.x)))
	z := int(math.floor(f64(pos.z)))
	return saved_floor_solid(saved_position_block_at(wld, gen, x, feet_y - 1, z))
		&& saved_body_clear(saved_position_block_at(wld, gen, x, feet_y, z))
		&& saved_body_clear(saved_position_block_at(wld, gen, x, feet_y + 1, z))
}

// jigsaw_structure_data is the jigsaw registry the client reads before
// StartGame. The server defines no jigsaw structures, but the four lists have
// to be there for the client to find them empty rather than missing.
fn jigsaw_structure_data() &packets.JigsawStructureDataPacket {
	mut root := nbt.new_compound()
	for key in ['processors', 'template_pools', 'jigsaws', 'structure_sets'] {
		root.set(key, nbt.Tag(nbt.List{
			element_type: nbt.tag_compound
		}))
	}
	return &packets.JigsawStructureDataPacket{
		jigsaw_structure_data_tag: nbt.RootTag{
			name: ''
			tag:  nbt.Tag(root)
		}
	}
}

// resume_saved_world moves this session onto the world it logged out of and
// reports whether the saved position still describes a place. An empty name is
// a save written before worlds were recorded and the default world is the only
// world it could have meant. A named world that is gone or unloaded is not: its
// coordinates would otherwise be read against the default world which is
// somewhere the player has never stood.
fn (mut s NetworkSession) resume_saved_world(name string) bool {
	if name == '' || name == s.world_name() {
		return true
	}
	mut wr := s.hub.world_runtime(name) or { return false }
	target := wr.world
	s.set_world_binding(wr, target.make_generator(s.hub.build_generator(target)))
	return true
}

// SpawnState is where player enters the world, resolved once by
// resolve_spawn_state and shared by everything start_game builds from it.
struct SpawnState {
	pos            model.Vector3
	pitch          f32
	yaw            f32
	dimension_id   int
	generator_type enums.GeneratorType
	spawn_point    world.SpawnPoint
}

// resolve_spawn_state picks player's spawn position. A generator provided
// default or a saved position from player_data_provider when one exists
// and still lands somewhere safe to stand.
//
// A save that exists but cannot be read is an error rather than a new player:
// spawning them with defaults would overwrite that save when they leave.
fn (mut s NetworkSession) resolve_spawn_state() !SpawnState {
	s.player.set_game_mode(player.gamemode_from_name(s.cfg.gamemode))
	// The world comes first: everything below reads the dimension, generator
	// and blocks of whichever world the session ends up on.
	mut saved := ?playerdb.PlayerData(none)
	if data := s.hub.player_data_provider.load(s.player_key()) {
		saved = data
	} else {
		if err !is playerdb.NotSaved {
			return err
		}
	}
	mut saved_position_stands := true
	if data := saved {
		saved_position_stands = s.resume_saved_world(data.world)
	}
	spawn_point := s.generator.spawn_point()
	dimension_id := if isnil(s.world) { world.overworld.id } else { s.world.dimension.id }
	generator_type := if dimension_id == world.nether.id {
		enums.GeneratorType.nether
	} else if dimension_id == world.the_end.id {
		enums.GeneratorType.the_end
	} else {
		enums.GeneratorType.overworld
	}
	mut pos := model.Vector3{f32(spawn_point.x), f32(spawn_point.y) + player_eye_height, f32(spawn_point.z)}
	mut pitch := f32(0.0)
	mut yaw := f32(0.0)
	if data := saved {
		saved_pos := model.Vector3{data.x, data.y, data.z}
		if saved_position_stands && safe_player_position_in_world(s.world, s.generator, saved_pos) {
			pos = saved_pos
		}
		pitch = data.pitch
		yaw = data.yaw
		s.player.set_loaded_items(data.items)
		s.player.set_ender_items(data.ender_items)
		s.player.set_hunger(player.HungerState{
			food_level: data.food_level
			saturation: data.saturation
			exhaustion: data.exhaustion
		})
		s.player.set_experience(player.ExperienceState{
			level:    data.experience_level
			progress: data.experience_progress
		})
		s.player.set_game_mode(gamemode_from_wire(data.gamemode))
		if data.has_last_death {
			s.player.set_last_death(model.Vector3{data.last_death_x, data.last_death_y, data.last_death_z})
		}
	}
	s.player.reset_position(pos)
	s.player.set_orientation(pitch, yaw, yaw)
	return SpawnState{
		pos:            pos
		pitch:          pitch
		yaw:            yaw
		dimension_id:   dimension_id
		generator_type: generator_type
		spawn_point:    spawn_point
	}
}

// build_start_game_packet assembles the StartGamePacket for spawn: the
// entry point's fixed defaults, plus the handful of fields (dimension,
// generator, spawn position, permission level, view distance) that vary per
// session.
fn (mut s NetworkSession) build_start_game_packet(spawn_state SpawnState) &packets.StartGamePacket {
	player_permission := if s.player.perm.op() {
		enums.PlayerPermissionLevel.operator
	} else {
		enums.PlayerPermissionLevel.member
	}
	mut start_packet := &packets.StartGamePacket{
		target_actor_id:                       protocol.actor_unique_id(i64(self_entity_runtime_id))
		target_runtime_id:                     protocol.actor_runtime_id(self_entity_runtime_id)
		actor_game_type:                       protocol.game_type(gamemode_to_wire(s.player.game_mode()))
		settings:                              types.LevelSettings{
			seed:                                         0
			spawn_settings:                               types.SpawnSettings{
				spawn_type:              enums.SpawnBiomeType.default
				user_defined_biome_name: ''
				dimension:               i32(spawn_state.dimension_id)
			}
			generator_type:                               spawn_state.generator_type
			game_type:                                    protocol.game_type(gamemode_to_wire(s.player.game_mode()))
			is_hardcore_enabled:                          false
			game_difficulty:                              unsafe { enums.Difficulty(s.hub.difficulty_value()) }
			default_spawn_block_position:                 types.NetworkBlockPosition{
				x: i32(spawn_state.spawn_point.x)
				y: i32(spawn_state.spawn_point.y)
				z: i32(spawn_state.spawn_point.z)
			}
			achievements_disabled:                        false
			editor_world_type:                            enums.EditorWorldType.non_editor
			is_created_in_editor:                         false
			is_exported_from_editor:                      false
			day_cycle_stop_time:                          0
			education_edition_offer:                      enums.EducationEditionOffer.@none
			education_features_enabled:                   false
			education_product_id:                         ''
			rain_level:                                   0
			lightning_level:                              0
			has_confirmed_platform_locked_content:        false
			multiplayer_enabled:                          true
			lan_broadcasting_enabled:                     false
			xbox_live_broadcast_setting:                  enums.GamePublishSetting.no_multi_play
			platform_broadcast_setting:                   enums.GamePublishSetting.no_multi_play
			commands_enabled:                             true
			texture_packs_required:                       false
			rule_data:                                    types.GameRuleLegacyData{}
			experiments:                                  types.Experiments{}
			bonus_chest_enabled:                          false
			starting_map_enabled:                         false
			player_permissions:                           u8(player_permission)
			server_chunk_tick_range:                      s.cfg.view_distance
			locked_behaviour_pack:                        false
			locked_resource_pack:                         false
			from_locked_template:                         false
			use_msa_gamer_tags:                           false
			from_template:                                false
			has_locked_template_settings:                 false
			only_spawn_v1_villagers:                      false
			persona_disabled:                             false
			custom_skins_disabled:                        false
			emote_chat_muted:                             false
			base_game_version:                            types.BaseGameVersion{
				value: protocol.minecraft_version
			}
			limited_world_width:                          0
			limited_world_depth:                          0
			nether_type:                                  spawn_state.dimension_id == world.nether.id
			edu_shared_uri_resource:                      types.EduSharedUriResource{}
			override_force_experimental_gameplay:         none
			chat_restriction_level:                       enums.ChatRestrictionLevel.@none
			disable_player_interactions:                  false
			server_editor_connection_policy:              0
			allow_anonymous_block_drops_in_editor_worlds: false
		}
		level_id:                              'Vedrock'
		level_name:                            s.cfg.motd
		template_content_identity:             ''
		is_trial:                              false
		movement_settings:                     types.SyncedPlayerMovementSettings{
			server_authoritative_block_breaking: true
		}
		current_level_time:                    0
		enchantment_seed:                      0
		block_properties:                      s.custom_block_entries()
		multiplayer_correlation_id:            '00000000-0000-0000-0000-000000000000'
		enable_item_stack_net_manager:         true
		server_version:                        protocol.minecraft_version
		player_property_data:                  nbt.RootTag{
			name: ''
			tag:  nbt.Tag(nbt.new_compound())
		}
		server_block_type_registry_checksum:   0
		world_template_id:                     protocol.uuid_from_bytes([]u8{len: 16})
		server_enabled_client_side_generation: false
		block_network_ids_are_hashes:          true
		network_permissions:                   types.NetworkPermissions{}
		server_join_information:               none
		server_id:                             ''
		world_id:                              ''
		scenario_id:                           ''
		owner_id:                              ''
	}
	start_packet.position[0] = spawn_state.pos.x
	start_packet.position[1] = spawn_state.pos.y
	start_packet.position[2] = spawn_state.pos.z
	start_packet.rotation[0] = spawn_state.pitch
	start_packet.rotation[1] = spawn_state.yaw
	return start_packet
}

fn (mut s NetworkSession) start_game() ! {
	// Refused before the session spawns, and a session that never spawned
	// leaves without saving, so the unreadable save stays on disk as it was.
	spawn_state := s.resolve_spawn_state() or {
		s.log.warn('Refusing ${s.player.identity.display_name}: ${err}')
		s.reject_bootstrap('Your saved player data could not be read')
		return
	}
	start_packet := s.build_start_game_packet(spawn_state)
	s.conn.transport.send(jigsaw_structure_data())!
	// The client builds its collision registry from this while it reads the
	// level, so it goes out ahead of StartGame. Only the vanilla shapes are
	// sent, but the client still resolves them by the names carried here.
	s.conn.transport.send(s.voxel_shapes())!
	s.conn.transport.send(start_packet)!
	s.conn.transport.send(s.item_registry())!
	// Sent unconditionally: the client resolves its own player actor against
	// this list, so the actor data below has nothing to attach to without it.
	s.conn.transport.send(&packets.AvailableActorIdentifiersPacket{
		actor_info_list: s.entity_identifiers()
	})!
	s.conn.transport.send(s.creative_content())!
	s.conn.transport.send(crafting_data_packet(s.hub.data))!
	s.conn.transport.send(biome_definition_list())!
	s.conn.transport.send(&packets.SetDifficultyPacket{
		difficulty: u32(s.hub.difficulty_value())
	})!
	s.conn.transport.send(&packets.UpdateAbilitiesPacket{
		data: s.build_abilities()
	})!
	s.conn.transport.send(adventure_settings())!
	s.conn.transport.send(s.update_attributes())!
	s.conn.transport.send(s.set_actor_data(s.player))!
	s.log.info('${s.player.identity.display_name} joined the game')
	s.conn.state = .play
	if s.pending_radius > 0 {
		radius := s.pending_radius
		s.pending_radius = 0
		s.handle_request_chunk_radius(packets.RequestChunkRadiusPacket{ chunk_radius: radius })!
	}
}

fn (mut s NetworkSession) handle_request_chunk_radius(p packets.RequestChunkRadiusPacket) ! {
	mut radius := p.chunk_radius
	if radius > s.cfg.view_distance {
		radius = s.cfg.view_distance
	}
	if radius < 1 {
		radius = 1
	}
	own := s.player.position()
	s.conn.transport.send(&packets.ChunkRadiusUpdatedPacket{
		chunk_radius: radius
	})!
	s.conn.transport.send(&packets.NetworkChunkPublisherUpdatePacket{
		new_view_position:   types.BlockPos{
			x: i32(own.x)
			y: i32(own.y)
			z: i32(own.z)
		}
		new_view_radius:     u32(radius * 16)
		server_built_chunks: []types.ChunkPos{}
	})!
	s.conn.transport.send(&packets.PlayStatusPacket{
		status: enums.PlayStatus.player_spawn
	})!
	s.queue_chunk_radius(radius, true)
}

// queue_chunk_radius hands a radius request to this session's single chunk
// radius worker. Only the newest request is kept, so a client spamming
// RequestChunkRadius costs one thread and one stream, not one of each per packet.
fn (mut s NetworkSession) queue_chunk_radius(radius int, initial bool) {
	s.radius_queue_mutex.lock()
	s.radius_queued = true
	s.radius_queued_value = radius
	s.radius_queued_initial = initial
	if s.radius_worker_running {
		s.radius_queue_mutex.unlock()
		return
	}
	s.radius_worker_running = true
	s.radius_queue_mutex.unlock()
	spawn s.run_chunk_radius_worker()
}

fn (mut s NetworkSession) run_chunk_radius_worker() {
	logger.name_thread('Chunk Stream/${s.player.identity.display_name}')
	defer {
		logger.unname_thread()
	}
	for {
		s.radius_queue_mutex.lock()
		if !s.radius_queued {
			s.radius_worker_running = false
			s.radius_queue_mutex.unlock()
			return
		}
		radius := s.radius_queued_value
		initial := s.radius_queued_initial
		s.radius_queued = false
		s.radius_queue_mutex.unlock()
		if initial {
			s.stream_spawn_chunks(radius)
		} else {
			s.handle_play_chunk_radius(packets.RequestChunkRadiusPacket{ chunk_radius: radius }) or {
				s.log.warn('Failed to stream requested chunks to ${s.player.identity.display_name}: ${err}')
			}
		}
	}
}

fn (mut s NetworkSession) stream_spawn_chunks(radius int) {
	s.chunk_stream_mutex.lock()
	defer {
		s.chunk_stream_mutex.unlock()
	}
	s.send_spawn_chunks(radius) or {
		s.log.debug('Initial chunk stream to ${s.player.identity.display_name} ended: ${err}')
		return
	}
	s.remember_chunk_window(radius)
	s.log.debug('Sent ${(radius * 2 + 1) * (radius * 2 + 1)} chunks to ${s.player.identity.display_name}')
}

fn should_stream_chunk_radius_async(state State, spawned bool) bool {
	return state == .play && spawned
}

fn (mut s NetworkSession) handle_play_chunk_radius_async(p packets.RequestChunkRadiusPacket) {
	s.queue_chunk_radius(p.chunk_radius, false)
}

fn (mut s NetworkSession) handle_play_chunk_radius(p packets.RequestChunkRadiusPacket) ! {
	mut radius := p.chunk_radius
	if radius > s.cfg.view_distance {
		radius = s.cfg.view_distance
	}
	if radius < 1 {
		radius = 1
	}
	s.chunk_stream_mutex.lock()
	defer {
		s.chunk_stream_mutex.unlock()
	}
	own := s.player.position()
	cx := int(math.floor(f64(own.x))) >> 4
	cz := int(math.floor(f64(own.z))) >> 4
	old_radius := s.view_radius
	old_cx := s.last_chunk_x
	old_cz := s.last_chunk_z
	s.send_packet(&packets.ChunkRadiusUpdatedPacket{
		chunk_radius: radius
	})!
	s.send_packet(&packets.NetworkChunkPublisherUpdatePacket{
		new_view_position:   types.BlockPos{
			x: i32(own.x)
			y: i32(own.y)
			z: i32(own.z)
		}
		new_view_radius:     u32(radius * 16)
		server_built_chunks: []types.ChunkPos{}
	})!
	if old_radius <= 0 {
		s.send_needed_chunks(cx, cz, radius)!
	} else if cx != old_cx || cz != old_cz || radius > old_radius {
		s.send_needed_chunks(cx, cz, radius)!
	}
	s.remember_chunk_window(radius)
}

// stream_chunks_if_moved checks whether movement crossed into a new chunk
// column, then sends the required columns to the generation worker so the
// world thread is not held up by chunk generation.
fn (mut s NetworkSession) stream_chunks_if_moved() {
	if !s.chunk_stream_mutex.try_lock() {
		return
	}
	if s.view_radius <= 0 {
		s.chunk_stream_mutex.unlock()
		return
	}
	own := s.player.position()
	cx := int(math.floor(f64(own.x))) >> 4
	cz := int(math.floor(f64(own.z))) >> 4
	old_cx := s.last_chunk_x
	old_cz := s.last_chunk_z
	if cx == old_cx && cz == old_cz && !s.chunk_resend_pending {
		s.chunk_stream_mutex.unlock()
		return
	}
	s.last_chunk_x = cx
	s.last_chunk_z = cz
	s.chunk_resend_pending = false
	radius := s.view_radius
	prune_sent_chunks(mut s.sent_chunks, cx, cz, radius)
	targets := chunk_send_targets(cx, cz, radius, s.sent_chunks)
	// Claim the columns before releasing the lock so a second movement event
	// does not queue them again. Anything that fails to reach the client from
	// here on has to be released again, or the column stays a hole until the
	// player leaves and re-enters the view radius.
	mut claimed := []u64{cap: targets.len}
	for target in targets {
		key := worldrt.chunk_cache_key(target.x, target.z)
		claimed << key
		s.sent_chunks[key] = true
	}
	s.chunk_stream_mutex.unlock()

	s.send_packet(&packets.NetworkChunkPublisherUpdatePacket{
		new_view_position:   types.BlockPos{
			x: i32(own.x)
			y: i32(own.y)
			z: i32(own.z)
		}
		new_view_radius:     u32(radius * 16)
		server_built_chunks: []types.ChunkPos{}
	}) or {
		s.forget_sent_chunks(claimed)
		return
	}
	if targets.len == 0 {
		return
	}
	// Only allow one generation batch per session at a time. If one is
	// already running, defer this batch to a later tick.
	if !s.chunk_gen_mutex.try_lock() {
		s.forget_sent_chunks(claimed)
		return
	}
	mut active_gen := s.hub.active_chunk_generation_count
	active_gen.add(1)
	binding := s.world_binding()
	spawn s.generate_and_deliver_chunks(binding, targets)
}

// generate_and_deliver_chunks builds and encodes the requested columns away
// from the world thread, using the world binding captured when they were
// scheduled.
//
// Concurrent block edits are not version checked here because their own
// UpdateBlockPacket broadcasts correct any stale column data afterward.
//
// Holds chunk_gen_mutex for its entire run, released via defer regardless
// of how it returns.
fn (mut s NetworkSession) generate_and_deliver_chunks(binding WorldBinding, targets []ChunkSendTarget) {
	logger.name_thread('Chunk Stream/${s.player.identity.display_name}')
	defer {
		logger.unname_thread()
	}
	defer {
		s.chunk_gen_mutex.unlock()
		mut active_gen := s.hub.active_chunk_generation_count
		active_gen.sub(1)
	}
	dim := if isnil(binding.world) { world.overworld } else { binding.world.dimension }
	mut pipeline := s.new_chunk_pipeline(binding.world_runtime, targets)
	mut batch := []protocol.Packet{cap: chunk_send_batch_size}
	mut batch_keys := []u64{cap: chunk_send_batch_size}
	for {
		target, result := pipeline.next_result() or { break }
		batch << s.chunk_delivery_packet_from_result(result, binding.world_runtime, binding.world, dim, target.x, target.z)
		batch << tile_data_packets(binding.world, target.x, target.z)
		batch_keys << worldrt.chunk_cache_key(target.x, target.z)
		if batch_keys.len >= chunk_send_batch_size {
			if !s.commit_chunk_batch(binding, batch.clone()) {
				s.forget_sent_chunks(batch_keys)
			}
			batch.clear()
			batch_keys.clear()
		}
	}
	if batch.len > 0 && !s.commit_chunk_batch(binding, batch.clone()) {
		s.forget_sent_chunks(batch_keys)
	}
}

// forget_sent_chunks releases columns claimed by stream_chunks_if_moved that
// never reached the client, so the next movement into range retries them.
fn (mut s NetworkSession) forget_sent_chunks(keys []u64) {
	if keys.len == 0 {
		return
	}
	s.chunk_stream_mutex.lock()
	for key in keys {
		s.sent_chunks.delete(key)
	}
	s.chunk_resend_pending = true
	s.chunk_stream_mutex.unlock()
}

// commit_chunk_batch returns generated columns to their original world.
// The world thread delivers them only if the same player is still
// registered under the captured epoch.
//
// Columns that have since moved outside the player's view radius may still
// be sent; this wastes bandwidth but does not send incorrect world data.
//
// Returns false when the batch could not be queued at all, which is the
// caller's cue to release the columns for a later retry.
fn (mut s NetworkSession) commit_chunk_batch(binding WorldBinding, batch []protocol.Packet) bool {
	if isnil(binding.world_runtime) {
		return false
	}
	mut wr := binding.world_runtime
	return wr.try_submit(ChunkDeliveryTask{
		id:      s.actor_id()
		packets: batch
	})
}

// ChunkDeliveryTask validates a generated chunk batch against the player's
// captured world binding, then queues it for delivery. Chunk streaming only
// runs for spawned players, so normal send_batch is sufficient here.
struct ChunkDeliveryTask {
	id      entity.ActorId
	packets []protocol.Packet
}

fn (t ChunkDeliveryTask) name() string {
	return 'ChunkDeliveryTask'
}

fn (t ChunkDeliveryTask) run(mut tx worldrt.WorldTx) {
	mut s := player_for_id(mut tx, t.id) or { return }
	s.send_batch(t.packets) or {}
}

fn (mut s NetworkSession) remember_chunk_window(radius int) {
	own := s.player.position()
	s.view_radius = radius
	s.last_chunk_x = int(math.floor(f64(own.x))) >> 4
	s.last_chunk_z = int(math.floor(f64(own.z))) >> 4
}

fn (mut s NetworkSession) reset_chunk_window() {
	s.chunk_stream_mutex.lock()
	s.view_radius = 0
	s.last_chunk_x = 0
	s.last_chunk_z = 0
	s.sent_chunks.clear()
	s.chunk_resend_pending = false
	s.chunk_stream_mutex.unlock()
}

fn (mut s NetworkSession) send_spawn_chunks(radius int) ! {
	own := s.player.position()
	cx := int(math.floor(f64(own.x))) >> 4
	cz := int(math.floor(f64(own.z))) >> 4
	s.sent_chunks.clear()
	s.send_needed_chunks(cx, cz, radius)!
}

// chunk_in_view reports whether the column (dx, dz) columns away from the
// player falls inside the view the client was told to keep.
//
// NetworkChunkPublisherUpdate publishes new_view_radius in blocks, and the
// client culls every column further away than that. A square sweep's corners
// sit radius * sqrt(2) columns out, so the client would drop them while the
// session still recorded them as sent - leaving a column that never renders
// and is never retried. Sweeping the circle the client actually keeps is what
// makes the two agree.
fn chunk_in_view(dx int, dz int, radius int) bool {
	return dx * dx + dz * dz <= radius * radius
}

fn chunk_send_targets(cx int, cz int, radius int, sent map[u64]bool) []ChunkSendTarget {
	mut targets := []ChunkSendTarget{cap: (radius * 2 + 1) * (radius * 2 + 1)}
	span := radius * 2 + 1
	for x in cx - radius .. cx + radius + 1 {
		for z in cz - radius .. cz + radius + 1 {
			key := worldrt.chunk_cache_key(x, z)
			if key in sent {
				continue
			}
			dx := x - cx
			dz := z - cz
			if !chunk_in_view(dx, dz, radius) {
				continue
			}
			targets << ChunkSendTarget{
				x:        x
				z:        z
				distance: dx * dx + dz * dz
				order:    (dx * dx + dz * dz) * span * span + (x - (cx - radius)) * span + (z - (cz - radius))
			}
		}
	}
	targets.sort(a.order < b.order)
	return targets
}

fn prune_sent_chunks(mut sent map[u64]bool, cx int, cz int, radius int) {
	mut keep := map[u64]bool{}
	for x in cx - radius .. cx + radius + 1 {
		for z in cz - radius .. cz + radius + 1 {
			if !chunk_in_view(x - cx, z - cz, radius) {
				continue
			}
			key := worldrt.chunk_cache_key(x, z)
			if key in sent {
				keep[key] = true
			}
		}
	}
	sent.clear()
	for key, value in keep {
		sent[key] = value
	}
}

// send_needed_chunks runs during both bootstrap and normal play, so it
// chooses direct or queued batch delivery from the session's current phase.
fn (mut s NetworkSession) send_needed_chunks(cx int, cz int, radius int) ! {
	binding := s.world_binding()
	wld := binding.world
	dim := if isnil(wld) { world.overworld } else { wld.dimension }
	prune_sent_chunks(mut s.sent_chunks, cx, cz, radius)
	targets := chunk_send_targets(cx, cz, radius, s.sent_chunks)
	mut pipeline := s.new_chunk_pipeline(binding.world_runtime, targets)
	mut batch := []protocol.Packet{cap: chunk_send_batch_size}
	mut batch_keys := []u64{cap: chunk_send_batch_size}
	for {
		target, result := pipeline.next_result() or { break }
		batch << s.chunk_delivery_packet_from_result(result, binding.world_runtime, wld, dim, target.x, target.z)
		batch << tile_data_packets(wld, target.x, target.z)
		batch_keys << worldrt.chunk_cache_key(target.x, target.z)
		if batch_keys.len >= chunk_send_batch_size {
			s.send_batch_maybe_queued(batch)!
			for key in batch_keys {
				s.sent_chunks[key] = true
			}
			batch.clear()
			batch_keys.clear()
			time.sleep(chunk_batch_pace)
		}
	}
	if batch.len > 0 {
		s.send_batch_maybe_queued(batch)!
		for key in batch_keys {
			s.sent_chunks[key] = true
		}
	}
}

// level_chunk_packet sends every section inline. Truncated mode, where only
// biome data goes inline and the client pulls sections with
// SubChunkRequestPacket, leaves it without the terrain it needs to spawn.
fn level_chunk_packet(dim world.Dimension, x int, z int, chunk world.Chunk) &packets.LevelChunkPacket {
	return &packets.LevelChunkPacket{
		chunk_position:                 types.ChunkPos{
			x: i32(x)
			z: i32(z)
		}
		dimension_id:                   dim.id
		sub_chunk_count:                u32(chunk.section_count())
		client_request_sub_chunk_limit: none
		cache_enabled:                  false
		serialized_chunk_data:          chunk.serialize()
	}
}

// level_chunk_packet_from_bytes builds the same packet as
// level_chunk_packet but from an already-serialized column.
fn level_chunk_packet_from_bytes(dim world.Dimension, x int, z int, section_count int, serialized []u8) &packets.LevelChunkPacket {
	return &packets.LevelChunkPacket{
		chunk_position:                 types.ChunkPos{
			x: i32(x)
			z: i32(z)
		}
		dimension_id:                   dim.id
		sub_chunk_count:                u32(section_count)
		client_request_sub_chunk_limit: none
		cache_enabled:                  false
		serialized_chunk_data:          serialized
	}
}

// empty_chunk_result returns a valid empty worldrt.ChunkResult for unavailable or
// cancelled chunk requests. It uses an initialized empty chunk rather than
// worldrt.ChunkResult's zero value whose sections are not sized for the dimension
// and are unsafe for downstream indexed access.
fn empty_chunk_result() worldrt.ChunkResult {
	empty := world.new_chunk()
	return worldrt.ChunkResult{
		serialized:    empty.serialize()
		section_count: empty.section_count()
	}
}

// generated_chunk resolves (cx, cz)'s decoded column through the world's shared
// chunk service rather than generating it per session. The copy is private to
// the caller, which is what lets it apply overrides.
fn (mut s NetworkSession) generated_chunk(wr &worldrt.WorldRuntime, cx int, cz int) world.Chunk {
	if isnil(wr) {
		return world.new_chunk()
	}
	mut svc := wr.chunk_service
	return svc.decoded_clone(cx, cz) or { world.new_chunk() }
}

// generated_chunk_result resolves one chunk through the world's shared chunk
// service and includes its cached serialized bytes and section count.
//
// This call blocks until that column is ready. For a view radius sweep, use
// ChunkPipeline so several columns are generated concurrently instead of
// resolving the sweep one column at a time.
fn (mut s NetworkSession) generated_chunk_result(wr &worldrt.WorldRuntime, cx int, cz int) worldrt.ChunkResult {
	if isnil(wr) {
		return empty_chunk_result()
	}
	mut svc := wr.chunk_service
	result := <-svc.request(cx, cz)
	if result.cancelled {
		return empty_chunk_result()
	}
	return result
}

// chunk_pipeline_depth bounds how many of a sweep's columns are in flight at
// once.
//
// Requesting the whole view radius up front kept every column that finished
// early buffered in its own channel until the consuming loop reached it - the
// entire radius, about 2MB of wire bytes, per joining player.
//
// One worker per column in flight is the useful ceiling: it lets a single
// joining player saturate the generation pool on its own, and anything beyond
// it only buys buffering. A shorter window measurably slows a small wave, and a
// longer one costs peak memory for no throughput.
//
// A function rather than a const: V does not guarantee the initialisation order
// of consts across files and one derived from the worker count read as zero.
fn chunk_pipeline_depth() int {
	return worldrt.chunk_worker_count()
}

// ChunkPipeline walks a sweep's targets in order while keeping at most
// chunk_pipeline_depth() generations queued ahead of the caller.
struct ChunkPipeline {
	targets []ChunkSendTarget
mut:
	runtime &worldrt.WorldRuntime = unsafe { nil }
	// pending is a ring of in flight requests: head is the next to resolve,
	// count is how many are queued.
	pending []chan worldrt.ChunkResult
	head    int
	count   int
	next    int
	taken   int
}

fn (mut s NetworkSession) new_chunk_pipeline(wr_in &worldrt.WorldRuntime, targets []ChunkSendTarget) ChunkPipeline {
	mut wr := unsafe { wr_in }
	mut depth := chunk_pipeline_depth()
	if depth < 1 {
		depth = 1
	}
	if targets.len < depth {
		depth = targets.len
	}
	mut p := ChunkPipeline{
		targets: targets
		runtime: wr
		pending: []chan worldrt.ChunkResult{len: if depth > 0 { depth } else { 1 }}
	}
	for p.count < depth {
		p.submit_next()
	}
	return p
}

fn (mut p ChunkPipeline) submit_next() {
	if p.next >= p.targets.len || p.count >= p.pending.len {
		return
	}
	target := p.targets[p.next]
	slot := (p.head + p.count) % p.pending.len
	if isnil(p.runtime) {
		ch := chan worldrt.ChunkResult{ cap: 1 }
		ch <- empty_chunk_result()
		p.pending[slot] = ch
	} else {
		mut svc := p.runtime.chunk_service
		p.pending[slot] = svc.request(target.x, target.z)
	}
	p.next++
	p.count++
}

// next_result returns the next target and its resolved column, in sweep order,
// and tops the window back up. none once every target has been returned.
fn (mut p ChunkPipeline) next_result() ?(ChunkSendTarget, worldrt.ChunkResult) {
	if p.taken >= p.targets.len {
		return none
	}
	target := p.targets[p.taken]
	ch := p.pending[p.head]
	p.head = (p.head + 1) % p.pending.len
	p.count--
	p.taken++
	p.submit_next()
	return target, resolve_chunk_result(ch)
}

// resolve_chunk_result drains one channel, normalizing a cancelled result the
// same way generated_chunk_result does for a single request.
fn resolve_chunk_result(ch chan worldrt.ChunkResult) worldrt.ChunkResult {
	result := <-ch
	if result.cancelled {
		return empty_chunk_result()
	}
	return result
}

// chunk_delivery_packet_from_result builds a LevelChunkPacket from an
// already resolved worldrt.ChunkResult.
//
// If the chunk has no block overrides, it reuses the cached serialized
// bytes. Otherwise it applies the current overrides and serializes a fresh
// chunk so preoverride bytes are never sent for modified terrain.
fn (mut s NetworkSession) chunk_delivery_packet_from_result(result worldrt.ChunkResult, wr &worldrt.WorldRuntime, wld &db.World, dim world.Dimension, cx int, cz int) protocol.Packet {
	overrides := if isnil(wld) { []db.BlockOverride{} } else { wld.overrides_in_chunk(cx, cz) }
	if overrides.len == 0 {
		return level_chunk_packet_from_bytes(dim, cx, cz, result.section_count, result.serialized)
	}
	mut chunk := s.generated_chunk(wr, cx, cz)
	apply_overrides_list(mut chunk, overrides)
	return level_chunk_packet(dim, cx, cz, chunk)
}

// chunk_delivery_packet resolves a single chunk and builds its packet.
//
// For a view radius sweep, use the pipelined chunk request path instead so
// multiple columns can be resolved concurrently by the chunk worker pool.
fn (mut s NetworkSession) chunk_delivery_packet(wr &worldrt.WorldRuntime, wld &db.World, dim world.Dimension, cx int, cz int) protocol.Packet {
	result := s.generated_chunk_result(wr, cx, cz)
	return s.chunk_delivery_packet_from_result(result, wr, wld, dim, cx, cz)
}

fn apply_overrides_list(mut chunk world.Chunk, overrides []db.BlockOverride) {
	for ov in overrides {
		chunk.set_block(ov.x & 15, ov.y, ov.z & 15, world.block_from_id(ov.id))
	}
}

fn apply_overrides(mut chunk world.Chunk, wld &db.World, cx int, cz int) {
	if isnil(wld) {
		return
	}
	apply_overrides_list(mut chunk, wld.overrides_in_chunk(cx, cz))
}

// tile_data_packets builds one BlockActorDataPacket per tile data entry
// (currently only sign text) in the given chunk column, so a freshly-loaded
// chunk shows existing sign text without waiting for a re-edit.
fn tile_data_packets(wld &db.World, cx int, cz int) []protocol.Packet {
	mut batch := []protocol.Packet{}
	if isnil(wld) {
		return batch
	}
	for entry in wld.tile_entries_in_chunk(cx, cz) {
		batch << &packets.BlockActorDataPacket{
			block_position:  protocol.block_pos(model.BlockPosition{entry.x, entry.y, entry.z})
			actor_data_tags: build_sign_nbt(entry.x, entry.y, entry.z, entry.text)
		}
	}
	return batch
}

fn subchunk_center(pos [3]i32) types.SubChunkPos {
	return types.SubChunkPos{
		x: pos[0]
		y: pos[1]
		z: pos[2]
	}
}

fn subchunk_height_map(height_map []int, abs_index int) (packets.HeightMapDataType, [272]i8) {
	section_min_y := abs_index * 16
	section_max_y := section_min_y + 15
	mut out := [272]i8{}
	mut all_too_high := true
	mut all_too_low := true
	for i, y in height_map {
		x := i / 16
		z := i % 16
		slot := z * 16 + x
		if y > section_max_y {
			out[slot] = 16
			all_too_low = false
		} else if y < section_min_y {
			out[slot] = -1
			all_too_high = false
		} else {
			out[slot] = i8(y - section_min_y)
			all_too_high = false
			all_too_low = false
		}
	}
	if all_too_high {
		return packets.HeightMapDataType.all_too_high, [272]i8{}
	}
	if all_too_low {
		return packets.HeightMapDataType.all_too_low, [272]i8{}
	}
	return packets.HeightMapDataType.has_data, out
}

// The protocol only bounds the offset list by the packet size, which allows
// hundreds of thousands. A full 32 chunk view is well under this.
const max_subchunk_request_offsets = 4096

// subchunk_column_in_range allows one column of slack past the view distance,
// since the client can ask for a column just before our position update lands.
fn subchunk_column_in_range(player_cx int, player_cz int, target_cx int, target_cz int, view_distance int) bool {
	limit := view_distance + 1
	return math.abs(target_cx - player_cx) <= limit && math.abs(target_cz - player_cz) <= limit
}

// handle_sub_chunk_request may run before outbound activation because
// SubChunkRequestPacket is accepted in play state without requiring spawn.
fn (mut s NetworkSession) handle_sub_chunk_request(p packets.SubChunkRequestPacket) ! {
	binding := s.world_binding()
	wld := binding.world
	dim := if isnil(wld) { world.overworld } else { wld.dimension }
	if p.dimension_type != dim.id {
		mut entries := []packets.SubChunkDataEntry{cap: p.sub_chunk_pos_offsets.len}
		for off in p.sub_chunk_pos_offsets {
			entries << packets.SubChunkDataEntry{
				sub_chunk_pos_offset:     off
				sub_chunk_request_result: .wrong_dimension
			}
		}
		s.send_maybe_queued(&packets.SubChunkPacket{
			cache_enabled:  false
			dimension_type: p.dimension_type
			center_pos:     subchunk_center(p.center_pos)
			sub_chunk_data: entries
		})!
		return
	}

	if p.sub_chunk_pos_offsets.len > max_subchunk_request_offsets {
		return error('sub chunk request for ${p.sub_chunk_pos_offsets.len} sub chunks exceeds the limit')
	}
	own := s.player.position()
	player_cx := int(math.floor(f64(own.x))) >> 4
	player_cz := int(math.floor(f64(own.z))) >> 4
	mut entries := []packets.SubChunkDataEntry{cap: p.sub_chunk_pos_offsets.len}
	mut height_cache := map[u64][]int{}
	// the client lists a column's sections back to back, so keeping just the
	// last column means one clone and override pass per column instead of per
	// section, without holding every column of a wide request at once
	mut last_column_key := u64(0)
	mut has_last_column := false
	mut chunk := world.Chunk{}
	mut tile_sent_columns := map[u64]bool{}
	for off in p.sub_chunk_pos_offsets {
		target_cx := int(p.center_pos[0]) + int(off.offset_x)
		target_cz := int(p.center_pos[2]) + int(off.offset_z)
		abs_index := int(p.center_pos[1]) + int(off.offset_y)
		// center_pos is client controlled, so without this a client could make
		// us generate and save chunks anywhere in the world
		if !subchunk_column_in_range(player_cx, player_cz, target_cx, target_cz, s.cfg.view_distance) {
			entries << packets.SubChunkDataEntry{
				sub_chunk_pos_offset:     off
				sub_chunk_request_result: .level_chunk_doesnt_exist
			}
			continue
		}
		cache_key := worldrt.chunk_cache_key(target_cx, target_cz)
		if !has_last_column || last_column_key != cache_key {
			chunk = s.generated_chunk(binding.world_runtime, target_cx, target_cz)
			apply_overrides(mut chunk, wld, target_cx, target_cz)
			last_column_key = cache_key
			has_last_column = true
		}
		if cache_key !in tile_sent_columns {
			tile_sent_columns[cache_key] = true
			for pkt in tile_data_packets(wld, target_cx, target_cz) {
				s.send_maybe_queued(pkt) or {}
			}
		}
		height_map := height_cache[cache_key] or {
			heights := chunk.height_map()
			height_cache[cache_key] = heights
			heights
		}
		height_map_type, height_map_data := subchunk_height_map(height_map, abs_index)
		terrain := chunk.serialize_subchunk(abs_index) or {
			entries << packets.SubChunkDataEntry{
				sub_chunk_pos_offset:     off
				sub_chunk_request_result: .index_out_of_bounds
			}
			continue
		}
		entries << packets.SubChunkDataEntry{
			sub_chunk_pos_offset:        off
			sub_chunk_request_result:    .success
			serialized_sub_chunk:        terrain
			height_map_data_type:        height_map_type
			height_map_data:             height_map_data
			render_height_map_data_type: height_map_type
			render_height_map_data:      height_map_data
		}
	}
	s.send_maybe_queued(&packets.SubChunkPacket{
		cache_enabled:  false
		dimension_type: p.dimension_type
		center_pos:     subchunk_center(p.center_pos)
		sub_chunk_data: entries
	})!
}

fn (mut s NetworkSession) handle_player_initialized(_ packets.SetLocalPlayerAsInitializedPacket) ! {
	if s.spawned {
		return
	}
	s.spawned = true
	// Must run before anything below: the worldrt.world_call right after this
	// registers the session and broadcasts back to it from the world
	// actor thread, before hub.add ever runs. That's the real first point
	// this session becomes reachable by another thread, not hub.add and
	// not the .play state change (bootstrap sends and chunk streaming
	// still happen directly, before this function runs).
	//
	// A false return means the session already started closing. Stop
	// here rather than registering a closing session into a world or Hub.
	if !s.activate_outbound() {
		return
	}
	mut wr := s.current_world_runtime()
	if !isnil(wr) {
		// Initial membership, existing player enumeration and join broadcasts
		// share one world actor call. Existing players are collected before
		// registration so the joining player is never included in its own list.
		// Later transfers use change_world's deregister/rebind/register path.
		mut self := s.self_ref()
		// The joining session is shown everyone already here and everyone
		// already here is shown the joiner. Both directions are built by the
		// viewer being shown because the id in each packet is that viewer's
		// own numbering.
		worldrt.world_call[bool]('PlayerInitialized', mut wr, fn [mut self] (mut tx worldrt.WorldTx) bool {
			for mut a in tx.wr.entities.player_actors() {
				mut other := as_network_session(mut a) or { continue }
				self.view_player_added(other.player)
			}
			register_player(mut tx, self)
			for mut v in viewers_except(mut tx, self.runtime_id) {
				v.view_player_added(self.player)
			}
			for e in tx.wr.entities.snapshot() {
				self.view_entity_spawn(e)
			}
			return true
		}) or {}
	}
	s.hub.add(s)
	s.hub.sync_scoreboard_for(mut s)
	if !isnil(wr) {
		s.player.show_active_effects(mut wr)
	}
	mut ctx := event.new_context(player.JoinData{
		player:  s.player
		message: '§e${s.player.identity.display_name} joined the game'
	})
	s.player.handler.on_player_join(mut ctx)
	if !ctx.is_cancelled() && ctx.val.message != '' {
		s.hub.broadcast_message(ctx.val.message)
	}
	inventory_packet := s.restore_inventory()
	s.send_packet(inventory_packet)!
	s.send_packet(s.armor_content_packet())!
	s.broadcast_armor()
	s.refresh_available_commands()
	s.log.debug('${s.player.identity.display_name} spawned in the world (${s.hub.count()} online)')
}

// refresh_available_commands rebuilds and resends the client's command
// list. The client only reads permission visibility once, so anything
// that changes what s.player.perm can do after spawn must call this, or
// the list stays stale until reconnect. Queued because permission changes
// may come from the owning world thread.
fn (mut s NetworkSession) refresh_available_commands() {
	available := s.hub.commands.available_commands(s)
	s.deliver(available)
}

// adventure_settings is the world wide movement and name tag policy, sent once
// on spawn. It says nothing about the player so it takes none.
fn adventure_settings() &packets.UpdateAdventureSettingsPacket {
	return &packets.UpdateAdventureSettingsPacket{
		adventure_settings: types.AdventureSettings{
			show_name_tags: true
			auto_jump:      true
		}
	}
}
