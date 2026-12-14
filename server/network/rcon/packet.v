module rcon

import encoding.binary

pub const type_response = 0
pub const type_command = 2
pub const type_auth_response = 2
pub const type_auth = 3

// auth_failed_id is the request id an auth response carries when the password was wrong.
pub const auth_failed_id = -1

// max_packet_size bounds the length prefix a client may send, so a peer cannot
// make the listener allocate whatever it claims.
pub const max_packet_size = 4096 + 10

// min_packet_size is an id, a type and the two terminating nul bytes.
const min_packet_size = 10

// max_response_body is how much output one response packet carries. Longer
// output goes out as several packets with the same id.
pub const max_response_body = 4096

// Packet is one Source RCON frame. The type field means different things in each
// direction: 2 is a command from the client and an auth response from the server.
pub struct Packet {
pub:
	id   int
	typ  int
	body string
}

// encode frames p as a little endian length prefixed packet.
pub fn encode(p Packet) []u8 {
	size := 4 + 4 + p.body.len + 2
	mut out := []u8{len: 4 + size}
	binary.little_endian_put_u32_at(mut out, u32(size), 0)
	binary.little_endian_put_u32_at(mut out, u32(p.id), 4)
	binary.little_endian_put_u32_at(mut out, u32(p.typ), 8)
	for i in 0 .. p.body.len {
		out[12 + i] = p.body[i]
	}
	return out
}

// decode_payload reads a packet from the bytes that follow its length prefix.
pub fn decode_payload(payload []u8) !Packet {
	if payload.len < min_packet_size {
		return error('rcon packet of ${payload.len} bytes is too short')
	}
	if payload[payload.len - 1] != 0 || payload[payload.len - 2] != 0 {
		return error('rcon packet is not nul terminated')
	}
	mut body := payload[8..payload.len - 2].bytestr()
	// some clients only send the body terminator, the pad byte then lands in here
	if end := body.index('\0') {
		body = body[..end]
	}
	return Packet{
		id:   int(binary.little_endian_u32_at(payload, 0))
		typ:  int(binary.little_endian_u32_at(payload, 4))
		body: body
	}
}

// payload_size validates a length prefix and returns how many bytes follow it.
pub fn payload_size(prefix []u8) !int {
	if prefix.len != 4 {
		return error('invalid rcon length prefix')
	}
	size := int(binary.little_endian_u32(prefix))
	if size < min_packet_size || size > max_packet_size {
		return error('rcon packet length ${size} is out of range')
	}
	return size
}

// split_body cuts output into response sized pieces. Empty output still gets
// one empty piece so the client sees an answer to its command.
pub fn split_body(body string) []string {
	if body.len <= max_response_body {
		return [body]
	}
	mut parts := []string{cap: body.len / max_response_body + 1}
	mut start := 0
	for start < body.len {
		end := if start + max_response_body < body.len {
			start + max_response_body
		} else {
			body.len
		}
		parts << body[start..end]
		start = end
	}
	return parts
}
