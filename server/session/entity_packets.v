module session

import bedrock_v.protocol
import server.effect
import server.entity
import bedrock_v.protocol.enums
import bedrock_v.protocol.packets
import bedrock_v.protocol.types

fn entity_metadata_entries(e &entity.Entity) []types.DataItem {
	mut flags := i64(0)
	if e.dimensions.has_collision {
		flags |= entity_flag_bit(protocol.entity_flag_has_collision)
	}
	if !e.no_gravity {
		flags |= entity_flag_bit(protocol.entity_flag_affected_by_gravity)
	}
	return [
		types.DataItem{
			data_item_id:   protocol.meta_key_flags
			data_item_type: types.DataItemInt64{
				value: flags
			}
		},
		types.DataItem{
			// Every actor needs an explicit scale or a real client has
			// nothing to size the model by.
			data_item_id:   protocol.meta_key_scale
			data_item_type: types.DataItemFloat{
				value: f32(1.0)
			}
		},
		types.DataItem{
			data_item_id:   protocol.meta_key_width
			data_item_type: types.DataItemFloat{
				value: e.dimensions.width
			}
		},
		types.DataItem{
			data_item_id:   protocol.meta_key_height
			data_item_type: types.DataItemFloat{
				value: e.dimensions.height
			}
		},
	]
}

// entity_attribute_entries is the health attribute a client needs at spawn.
fn entity_attribute_entries(e &entity.Entity) []packets.AttributeEntry {
	return [
		packets.AttributeEntry{
			attribute_name: 'minecraft:health'
			min_value:      0.0
			current_value:  e.health
			max_value:      entity.mob_max_health
		},
	]
}

// entity_spawn_packet puts "e"ntity into a client's world. An item on the ground is a
// different packet from everything else.
fn (mut s NetworkSession) entity_spawn_packet(e &entity.Entity) protocol.Packet {
	if e.behaviour is entity.ItemBehaviour {
		item_stack := e.behaviour.stack
		mut packet := &packets.AddItemActorPacket{
			target_actor_id:   protocol.actor_unique_id(i64(s.wire_id_for(e.runtime_id)))
			target_runtime_id: protocol.actor_runtime_id(s.wire_id_for(e.runtime_id))
			item:              protocol.item_descriptor(item_stack)
			entity_data:       entity_metadata_entries(e)
			from_fishing:      false
		}
		packet.position[0] = e.pos.x
		packet.position[1] = e.pos.y
		packet.position[2] = e.pos.z
		packet.velocity[0] = e.velocity.x
		packet.velocity[1] = e.velocity.y
		packet.velocity[2] = e.velocity.z
		return packet
	}
	mut packet := &packets.AddActorPacket{
		target_actor_id:   protocol.actor_unique_id(i64(s.wire_id_for(e.runtime_id)))
		target_runtime_id: protocol.actor_runtime_id(s.wire_id_for(e.runtime_id))
		actor_type:        e.identifier
		y_head_rotation:   e.head_yaw
		y_body_rotation:   e.yaw
		attributes:        entity_attribute_entries(e)
		actor_data:        entity_metadata_entries(e)
		synced_properties: types.PropertySyncData{}
		actor_links:       []types.ActorLink{}
	}
	packet.position[0] = e.pos.x
	packet.position[1] = e.pos.y
	packet.position[2] = e.pos.z
	packet.velocity[0] = e.velocity.x
	packet.velocity[1] = e.velocity.y
	packet.velocity[2] = e.velocity.z
	packet.rotation[0] = e.pitch
	packet.rotation[1] = e.yaw
	return packet
}

fn (mut s NetworkSession) entity_despawn_packet(e &entity.Entity) &packets.RemoveActorPacket {
	return &packets.RemoveActorPacket{
		target_actor_id: protocol.actor_unique_id(i64(s.wire_id_for(e.runtime_id)))
	}
}

fn (mut s NetworkSession) entity_move_packet(e &entity.Entity) &packets.MoveActorAbsolutePacket {
	return &packets.MoveActorAbsolutePacket{
		move_data: types.MoveActorAbsoluteData{
			actor_runtime_id: protocol.actor_runtime_id(s.wire_id_for(e.runtime_id))
			header:           i8(protocol.move_actor_flag_on_ground)
			position_x:       e.pos.x
			position_y:       e.pos.y
			position_z:       e.pos.z
			rotation_x:       protocol.rotation_byte(e.pitch)
			rotation_y:       protocol.rotation_byte(e.yaw)
			rotation_y_head:  protocol.rotation_byte(e.head_yaw)
		}
	}
}

// entity_health_update_packet reports the current health so a client watching
// this entity's bar sees the new value.
fn (mut s NetworkSession) entity_health_update_packet(e &entity.Entity) &packets.UpdateAttributesPacket {
	return &packets.UpdateAttributesPacket{
		target_runtime_id:       protocol.actor_runtime_id(s.wire_id_for(e.runtime_id))
		attribute_list:          [
			packets.AttributeData{
				min_value:           0.0
				max_value:           entity.mob_max_health
				current_value:       e.health
				default_min:         0.0
				default_max:         entity.mob_max_health
				default_value:       entity.mob_max_health
				attribute_name:      'minecraft:health'
				attribute_modifiers: []packets.AttributeModifier{}
			},
		]
		ticks_since_sim_started: 0
	}
}

fn (mut s NetworkSession) entity_mob_effect_packet(e &entity.Entity, ef effect.Effect, event_id packets.MobEffectEvent) &packets.MobEffectPacket {
	return &packets.MobEffectPacket{
		target_runtime_id:     protocol.actor_runtime_id(s.wire_id_for(e.runtime_id))
		event_id:              event_id
		effect_id:             ef.effect_type().id
		effect_amplifier:      ef.level() - 1
		show_particles:        !ef.particles_hidden()
		effect_duration_ticks: ef.duration_ticks()
		tick:                  u64(ef.tick())
		ambient:               ef.ambient()
	}
}

// NetworkSession as an entity.Viewer. Same idea as viewer.v for players: the
// entity reports what happened, this turns it into what a client is sent.

fn (mut s NetworkSession) view_entity_spawn(e &entity.Entity) {
	s.deliver(s.entity_spawn_packet(e))
}

// view_entity_despawn skips entities this session was never shown, and drops
// the numbering afterwards so the maps don't grow with every entity that ever
// lived in the world. The id counter itself never goes back, so a later actor
// can't be confused with this one.
fn (mut s NetworkSession) view_entity_despawn(e &entity.Entity) {
	if _ := s.known_wire_id(e.runtime_id) {
		s.deliver(s.entity_despawn_packet(e))
		s.release_wire_id(e.runtime_id)
	}
}

fn (mut s NetworkSession) view_entity_movement(e &entity.Entity) {
	s.deliver(s.entity_move_packet(e))
}

fn (mut s NetworkSession) view_entity_health(e &entity.Entity) {
	s.deliver(s.entity_health_update_packet(e))
}

fn (mut s NetworkSession) view_entity_hurt(e &entity.Entity) {
	s.deliver(&packets.ActorEventPacket{
		target_runtime_id: protocol.actor_runtime_id(s.wire_id_for(e.runtime_id))
		event_id:          enums.ActorEvent.hurt
		data:              0
	})
}

// The removal first clears whatever the client is already drawing for that
// effect, so a refreshed duration or a raised level replaces the old one
// rather than stacking with it.
fn (mut s NetworkSession) view_entity_effect_added(e &entity.Entity, ef effect.Effect) {
	s.deliver(s.entity_mob_effect_packet(e, ef, packets.MobEffectEvent.add))
}

fn (mut s NetworkSession) view_entity_effect_removed(e &entity.Entity, typ effect.Type) {
	s.deliver(&packets.MobEffectPacket{
		target_runtime_id: protocol.actor_runtime_id(s.wire_id_for(e.runtime_id))
		event_id:          packets.MobEffectEvent.remove
		effect_id:         typ.id
	})
}
