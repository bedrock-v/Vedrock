module network

import encoding.base64
import json2
import bedrock_v.nbt
import bedrock_v.protocol.packets
import bedrock_v.protocol.types
import server.item

struct CreativeEntry {
	id              string
	group_index     int
	block_state_b64 string
	damage          int
	nbt_b64         string
}

struct CreativeGroup {
	creative_category int
	name              string
	icon              CreativeEntry
}

struct CreativeData {
	groups []CreativeGroup
	items  []CreativeEntry
}

struct Catalogue {
	packet &packets.CreativeContentPacket
	names  []string
}

const catalogue = creative_catalogue()

fn (e CreativeEntry) descriptor() types.NetworkItemInstanceDescriptor {
	mut hash := i32(0)
	if e.block_state_b64 != '' {
		if result := nbt.decode(base64.decode(e.block_state_b64), encoding: .little_endian) {
			tag := result.root.tag
			if tag is nbt.Compound { hash = i32(number(tag, 'network_id') or { 0 }) }
		}
	}
	return types.NetworkItemInstanceDescriptor{
		id:               item.numeric(e.id) or { 0 }
		stack_size:       1
		aux_value:        u32(e.damage)
		block_runtime_id: hash
		blocking:         e.id == 'minecraft:shield'
	}
}

fn creative_catalogue() Catalogue {
	data := $embed_file('../../data/creative_items.json').to_string()
	src := json2.decode[CreativeData](data) or { panic(err) }
	mut packet := &packets.CreativeContentPacket{}
	mut names := []string{}
	for group in src.groups {
		packet.groups << packets.CreativeItemGroup{
			name:     group.name
			category: unsafe { packets.CreativeItemCategory(group.creative_category) }
			icon:     group.icon.descriptor()
		}
	}
	for entry in src.items {
		if entry.nbt_b64 != '' || entry.damage != 0 || entry.group_index < 0 || entry.group_index >= packet.groups.len {
			continue
		}
		desc := entry.descriptor()
		if desc.id == 0 { continue }
		names << entry.id
		packet.contents << packets.CreativeItemData{
			creative_net_id: u32(names.len)
			item_instance:   desc
			group_id:        u32(entry.group_index)
		}
	}
	return Catalogue{packet, names}
}

pub fn creative_stack(id u32) ?item.Stack {
	if id == 0 || id > u32(catalogue.names.len) { return none }
	entry := catalogue.packet.contents[id - 1]
	return item.Stack{ name: catalogue.names[id - 1], block_hash: u32(entry.item_instance.block_runtime_id) }
}
