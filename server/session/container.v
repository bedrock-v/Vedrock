module session

import bedrock_v.protocol.enums
import bedrock_v.protocol.packets
import bedrock_v.protocol.types
import server.item
import server.world
import server.world.block
import bedrock_v.nbt
import server.enchant

fn (pl &Player) container(mut tx world.Tx, pos world.BlockPos) ?&world.Container {
	id := tx.block(pos, 0)?
	match block.vanilla().state(id).name {
		'minecraft:ender_chest' { return pl.ender }
		'minecraft:enchanting_table' { return pl.table }
		else { return tx.container(pos) }
	}
}

fn (pl &Player) near(pos world.BlockPos) bool {
	dx := f64(pos.x) + 0.5 - pl.position[0]
	dy := f64(pos.y) + 0.5 - pl.position[1]
	dz := f64(pos.z) + 0.5 - pl.position[2]
	return dx * dx + dy * dy + dz * dz <= 64
}

fn (mut pl Player) open_window(mut tx world.Tx, position types.NetworkBlockPosition) {
	pos := world.BlockPos{position.x, position.y, position.z}
	if !pl.near(pos) { return }
	c := pl.container(mut tx, pos) or { return }
	if current := pl.window {
		if current == pos { return }
		pl.close_window(true)
	}
	pl.window = pos
	pl.window_revision = max_u64
	pl.progress = [-1, -1, -1]!
	if other := c.second {
		pl.chest_pair(c.pos, other, true)
		pl.chest_pair(other, c.pos, false)
	}
	pl.replies << &packets.ContainerOpenPacket{
		container_id:    .first
		container_type:  match c.kind {
			'enchanting_table' { enums.ContainerType.enchantment }
			'furnace' { enums.ContainerType.furnace }
			'blast_furnace' { enums.ContainerType.blast_furnace }
			'smoker' { enums.ContainerType.smoker }
			'hopper' { enums.ContainerType.hopper }
			'dropper' { enums.ContainerType.dropper }
			'dispenser' { enums.ContainerType.dispenser }
			else { enums.ContainerType.container }
		}
		position:        position
		target_actor_id: types.ActorUniqueID{ value: -1 }
	}
	pl.sync_window(mut tx)
}

fn (mut pl Player) chest_pair(pos world.BlockPos, other world.BlockPos, lead bool) {
	mut tag := nbt.new_compound()
	tag.set('id', nbt.Tag('Chest'))
	tag.set('x', nbt.Tag(i32(pos.x)))
	tag.set('y', nbt.Tag(i32(pos.y)))
	tag.set('z', nbt.Tag(i32(pos.z)))
	tag.set('pairx', nbt.Tag(i32(other.x)))
	tag.set('pairz', nbt.Tag(i32(other.z)))
	tag.set('pairlead', nbt.Tag(i8(lead)))
	pl.replies << &packets.BlockActorDataPacket{
		block_position:  types.NetworkBlockPosition{ x: pos.x, y: pos.y, z: pos.z }
		actor_data_tags: nbt.RootTag{ tag: tag }
	}
}

fn (mut pl Player) close_window(server bool) {
	if pl.window == none { return }
	pl.window = none
	pl.replies << &packets.ContainerClosePacket{
		container_id:           .first
		container_type:         .@none
		server_initiated_close: server
	}
}

fn descriptor(stack item.Stack) types.NetworkItemStackDescriptorV2 {
	if stack.count == 0 { return types.NetworkItemStackDescriptorV2{} }
	mut raw := []u8{}
	if stack.enchants.len > 0 || stack.damage > 0 {
		mut tag := nbt.new_compound()
		if stack.enchants.len > 0 { tag.set('ench', enchant.ench_nbt(stack.enchants)) }
		if stack.damage > 0 { tag.set('Damage', nbt.Tag(i32(stack.damage))) }
		raw = nbt.encode(nbt.RootTag{ tag: tag }, encoding: .little_endian)
	}
	return types.NetworkItemStackDescriptorV2{
		user_data_buffer: raw
		block_runtime_id: stack.block_hash
		blocking:         stack.name == 'minecraft:shield'
		id:               item.numeric(stack.name) or { 0 }
		stack_size:       u16(stack.count)
		net_id:           stack.id
	}
}

fn (mut pl Player) sync_inventory() {
	pl.sync_armor()
	pl.replies << &packets.InventoryContentPacket{
		inventory_id:        0
		slots:               pl.inventory[..36].map(descriptor(it))
		container_name_data: types.FullContainerName{ container: .inventory_container }
	}
}

fn (mut pl Player) sync_window(mut tx world.Tx) {
	pos := pl.window or { return }
	if !pl.near(pos) {
		pl.close_window(true)
		return
	}
	c := pl.container(mut tx, pos) or {
		pl.close_window(true)
		return
	}
	if pl.window_revision != c.revision {
		if c.kind == 'enchanting_table' {
			pl.send_offers(tx, pos)
		}
		pl.replies << &packets.InventoryContentPacket{
			inventory_id:        1
			slots:               c.slots.map(descriptor(it))
			container_name_data: types.FullContainerName{ container: .dynamic_container, dynamic_id: 1 }
		}
		pl.window_revision = c.revision
	}
	if c.slots.len == 3 {
		progress := [c.cook, c.burn, c.total]!
		for i, value in progress {
			if value != pl.progress[i] {
				pl.replies << &packets.ContainerSetDataPacket{ container_id: .first, id: i, value: value }
			}
		}
		pl.progress = progress
	}
}
