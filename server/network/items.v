module network

import bedrock_v.protocol.enums
import bedrock_v.protocol.packets
import server.item

const components = item_components()

fn item_components() &packets.ItemComponentPacket {
	mut entries := []packets.ItemsEntry{cap: item.definitions.len}
	for entry in item.definitions {
		entries << packets.ItemsEntry{
			component_item_name: entry.name
			runtime_id:          entry.id
			is_component_based:  entry.component_based
			version:             match entry.version {
				0 { enums.ItemVersion.legacy }
				1 { enums.ItemVersion.data_driven }
				else { enums.ItemVersion.@none }
			}
			component_data:      empty_compound()
		}
	}
	return &packets.ItemComponentPacket{ items: entries }
}
