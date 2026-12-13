module network

import compress.deflate
import bedrock_v.protocol.serializer

// A NetherNet message carries the batch on its own: the first byte is the
// compression marker below, with no game packet header in front of it.
pub const compression_flate = u8(0x00)
pub const compression_none = u8(0xff)

// Inbound frame bounds - a malformed or hostile peer must never drive
// unbounded work. All values are hard limits; a violation aborts decode and
// the caller disconnects the peer. Sized generously above vanilla traffic so
// legitimate clients are unaffected.
pub const max_compressed_batch = 2 * 1024 * 1024 // wire bytes accepted per read
pub const max_decompressed_batch = 8 * 1024 * 1024 // guards against decompression bombs
pub const max_packets_per_batch = 512
pub const max_single_packet = 2 * 1024 * 1024

pub fn encode_batch(packets [][]u8, compression_enabled bool, threshold int) ![]u8 {
	mut bw := serializer.new_writer()
	for pkt in packets {
		bw.write_varuint32(u32(pkt.len))
		bw.write_raw(pkt)
	}
	batch := bw.bytes()
	if !compression_enabled {
		return batch
	}
	mut out := []u8{}
	if batch.len < threshold {
		out << compression_none
		out << batch
		return out
	}
	out << compression_flate
	// raw deflate: no zlib header flag, matches bedrock flate batch framing
	out << deflate.compress_raw(batch)!
	return out
}

// batch_body strips the compression marker and inflates. The packets are
// cloned out of the result later, so it borrows payload instead of copying it.
fn batch_body(payload []u8, compression_enabled bool) ![]u8 {
	if !compression_enabled {
		return payload
	}
	algorithm := payload[0]
	return match algorithm {
		compression_none {
			payload[1..]
		}
		compression_flate {
			// bounded, so a small flate bomb is cut off at the limit instead of
			// inflating to gigabytes first
			deflate.decompress_raw_bounded(payload[1..], max_decompressed_batch) or {
				return error('decompressing batch: ${err}')
			}.decoded
		}
		else {
			error('unknown compression algorithm 0x${algorithm.hex()}')
		}
	}
}

pub fn decode_batch(payload []u8, compression_enabled bool) ![][]u8 {
	if payload.len == 0 {
		return error('empty batch payload')
	}
	if payload.len > max_compressed_batch {
		return error('batch payload too large: ${payload.len} bytes')
	}
	batch := batch_body(payload, compression_enabled)!
	mut r := serializer.new_reader(batch)
	mut packets := [][]u8{}
	for r.remaining() > 0 {
		length := int(r.read_varuint32()!)
		if length == 0 {
			return error('empty packet in batch')
		}
		if length > max_single_packet {
			return error('packet in batch too large: ${length} bytes')
		}
		packets << r.read_raw(length)!
		if packets.len > max_packets_per_batch {
			return error('too many packets in batch (> ${max_packets_per_batch})')
		}
	}
	return packets
}
