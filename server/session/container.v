module session

import bedrock_v.protocol.enums
import bedrock_v.protocol.packets
import bedrock_v.protocol.types
import server.item
import server.world

fn (pl &Player) near(pos world.BlockPos) bool {
	dx := f64(pos.x) + 0.5 - pl.position[0]
	dy := f64(pos.y) + 0.5 - pl.position[1]
	dz := f64(pos.z) + 0.5 - pl.position[2]
	return dx * dx + dy * dy + dz * dz <= 64
}

fn (mut pl Player) open_window(mut tx world.Tx, position types.NetworkBlockPosition) {
	pos := world.BlockPos{position.x, position.y, position.z}
	if !pl.near(pos) { return }
	c := tx.container(pos) or { return }
	if current := pl.window {
		if current == pos { return }
		pl.close_window(true)
	}
	pl.window = pos
	pl.window_revision = max_u64
	pl.progress = [-1, -1, -1]!
	pl.replies << &packets.ContainerOpenPacket{
		container_id:    .first
		container_type:  match c.kind {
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
	return types.NetworkItemStackDescriptorV2{
		id:         item.numeric(stack.name) or { 0 }
		stack_size: u16(stack.count)
		net_id:     stack.id
	}
}

fn (mut pl Player) sync_inventory() {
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
	c := tx.container(pos) or {
		pl.close_window(true)
		return
	}
	if pl.window_revision != c.revision {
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
