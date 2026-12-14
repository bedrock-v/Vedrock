module query

import crypto.hmac
import crypto.rand
import crypto.sha256
import encoding.binary
import net
import sync.stdatomic
import time

const magic_0 = u8(0xfe)
const magic_1 = u8(0xfd)
const type_handshake = u8(0x09)
const type_stat = u8(0x00)

// header_size is the magic, the type and the session id.
const header_size = 7
const basic_stat_size = header_size + 4
// a full stat request is a basic one padded with four more bytes
const full_stat_size = basic_stat_size + 4

// token_period is how long a challenge token stays current. The previous one is
// still accepted, so a token lives between one and two periods.
const token_period = i64(30)

// Status is what the server reports about itself.
pub struct Status {
pub:
	motd        string
	game_type   string = 'SMP'
	game_id     string = 'MINECRAFTPE'
	version     string
	plugins     string
	map_name    string
	num_players int
	max_players int
	host_port   int
	host_ip     string
	players     []string
}

// StatusSource builds a fresh Status for each stat request, from the responder thread.
pub interface StatusSource {
mut:
	status() Status
}

// Responder answers GameSpy4 style query requests on one UDP address. Stat
// requests need a challenge token from a handshake first, so a spoofed source
// address cannot be used to bounce the larger replies at someone else.
@[heap]
pub struct Responder {
	secret []u8
mut:
	socket  &net.UdpConn
	source  StatusSource
	running &stdatomic.AtomicVal[bool] = stdatomic.new_atomic[bool](false)
}

pub fn listen(address string, source StatusSource) !&Responder {
	secret := rand.bytes(32)!
	mut socket := net.listen_udp(address)!
	socket.set_read_timeout(time.second)
	mut r := &Responder{
		secret: secret
		socket: socket
		source: source
	}
	r.running.store(true)
	return r
}

// addr is the address the responder ended up bound to.
pub fn (r &Responder) addr() !net.Addr {
	return r.socket.sock.address()
}

// serve answers requests until close is called. It blocks, so run it on its own thread.
pub fn (mut r Responder) serve() {
	mut buf := []u8{len: 64}
	for r.running.load() {
		n, from := r.socket.read(mut buf) or { continue }
		reply := r.respond(buf[..n], host_of(from), time.now().unix()) or { continue }
		r.socket.write_to(from, reply) or {}
	}
}

pub fn (mut r Responder) close() {
	if !r.running.load() {
		return
	}
	r.running.store(false)
	r.socket.close() or {}
}

// respond builds the reply to one datagram from host, or none when it gets no answer.
fn (mut r Responder) respond(request []u8, host string, now i64) ?[]u8 {
	if request.len < header_size || request[0] != magic_0 || request[1] != magic_1 {
		return none
	}
	session := request[3..header_size]
	match request[2] {
		type_handshake {
			mut out := [type_handshake]
			out << session
			out << r.token(host, now / token_period).str().bytes()
			out << 0
			return out
		}
		type_stat {
			if request.len != basic_stat_size && request.len != full_stat_size {
				return none
			}
			token := int(binary.big_endian_u32_at(request, header_size))
			epoch := now / token_period
			if token != r.token(host, epoch) && token != r.token(host, epoch - 1) {
				return none
			}
			status := r.source.status()
			if request.len == full_stat_size {
				return full_stat(session, status)
			}
			return basic_stat(session, status)
		}
		else {
			return none
		}
	}
}

// token is bound to the asking host and the time period, so nothing needs to be
// remembered between a handshake and the stat that follows it.
fn (r &Responder) token(host string, epoch i64) int {
	mac := hmac.new(r.secret, '${host}/${epoch}'.bytes(), sha256.sum, sha256.block_size)
	return int(binary.big_endian_u32(mac) & 0x7fffffff)
}

fn basic_stat(session []u8, status Status) []u8 {
	mut out := [type_stat]
	out << session
	for value in [status.motd, status.game_type, status.map_name, status.num_players.str(),
		status.max_players.str()] {
		put_string(mut out, value)
	}
	// the one little endian field in the whole format
	mut port := []u8{len: 2}
	binary.little_endian_put_u16(mut port, u16(status.host_port))
	out << port
	put_string(mut out, status.host_ip)
	return out
}

fn full_stat(session []u8, status Status) []u8 {
	mut out := [type_stat]
	out << session
	put_string(mut out, 'splitnum')
	out << [u8(0x80), 0]
	pairs := [
		['hostname', status.motd],
		['gametype', status.game_type],
		['game_id', status.game_id],
		['version', status.version],
		['plugins', status.plugins],
		['map', status.map_name],
		['numplayers', status.num_players.str()],
		['maxplayers', status.max_players.str()],
		['hostport', status.host_port.str()],
		['hostip', status.host_ip],
	]
	for pair in pairs {
		put_string(mut out, pair[0])
		put_string(mut out, pair[1])
	}
	out << 0
	out << [u8(0x01)]
	put_string(mut out, 'player_')
	out << 0
	for name in status.players {
		put_string(mut out, name)
	}
	out << 0
	return out
}

// put_string writes value nul terminated, dropping any nul inside it that would
// cut the field short.
fn put_string(mut out []u8, value string) {
	for b in value.bytes() {
		if b != 0 {
			out << b
		}
	}
	out << 0
}

fn host_of(addr net.Addr) string {
	text := addr.str()
	if text.contains(']:') {
		return text.all_before(']:').all_after('[')
	}
	return text.all_before_last(':')
}
