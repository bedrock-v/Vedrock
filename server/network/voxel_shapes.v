module network

import json2
import bedrock_v.protocol.packets

// vanilla_voxel_shapes is the vanilla shape table, converted once from the
// embedded box data.
const vanilla_voxel_shapes = voxel_shapes($embed_file('voxel_shapes.json').to_string()) or {
	panic('network: the embedded voxel shapes: ${err}')
}

// BoxShape is one entry of the embedded data. Box corners are in sixteenths of
// a block. Unnamed shapes have no identifier.
struct BoxShape {
	identifier string
	boxes      [][][]int
}

// voxel_shapes converts the embedded box data into the packet. A name refers to
// its shape by position, the shapes keep the order of the data.
fn voxel_shapes(text string) !&packets.VoxelShapesPacket {
	shapes := json2.decode[[]BoxShape](text)!
	mut out := &packets.VoxelShapesPacket{}
	for i, shape in shapes {
		out.shapes << voxel_shape(shape.boxes) or {
			return error('shape ${i} (${shape.identifier}): ${err}')
		}
		if shape.identifier != '' {
			out.names << packets.VoxelShapeName{
				name:  shape.identifier
				index: u16(i)
			}
		}
	}
	return out
}

// voxel_shape cuts the space the boxes span at each of their edges, then sets
// the bit of every cell a box covers. Bits run x, then y, then z fastest, eight
// to a byte from the least significant. A shape with no boxes is one grid line
// at 0 on each axis and no cells.
fn voxel_shape(boxes [][][]int) !packets.VoxelShape {
	for b in boxes {
		if b.len != 2 || b[0].len != 3 || b[1].len != 3 {
			return error('a box is not two corners of three coordinates')
		}
	}
	xs := edges(boxes, 0)
	ys := edges(boxes, 1)
	zs := edges(boxes, 2)
	size := [xs.len - 1, ys.len - 1, zs.len - 1]
	if size.any(it > 255) {
		return error('the grid is ${size} cells, more than a byte can count')
	}
	mut storage := []u8{len: (size[0] * size[1] * size[2] + 7) / 8}
	for i in 0 .. size[0] {
		for j in 0 .. size[1] {
			for k in 0 .. size[2] {
				if !covered(boxes, xs[i], ys[j], zs[k], xs[i + 1], ys[j + 1], zs[k + 1]) {
					continue
				}
				bit := (i * size[1] + j) * size[2] + k
				storage[bit / 8] |= u8(1) << (bit % 8)
			}
		}
	}
	return packets.VoxelShape{
		cells:         packets.VoxelShapeCells{
			size:    [u8(size[0]), u8(size[1]), u8(size[2])]!
			storage: storage
		}
		x_coordinates: xs.map(f32(it) / 16)
		y_coordinates: ys.map(f32(it) / 16)
		z_coordinates: zs.map(f32(it) / 16)
	}
}

fn edges(boxes [][][]int, axis int) []int {
	if boxes.len == 0 {
		return [0]
	}
	mut seen := map[int]bool{}
	for b in boxes {
		seen[b[0][axis]] = true
		seen[b[1][axis]] = true
	}
	mut out := seen.keys()
	out.sort()
	return out
}

// covered reports whether one box contains the whole cell. Boxes that only
// touch or partly overlap it don't set it.
fn covered(boxes [][][]int, x0 int, y0 int, z0 int, x1 int, y1 int, z1 int) bool {
	for b in boxes {
		if b[0][0] <= x0 && x1 <= b[1][0] && b[0][1] <= y0 && y1 <= b[1][1] && b[0][2] <= z0
			&& z1 <= b[1][2] {
			return true
		}
	}
	return false
}
