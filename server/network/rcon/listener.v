module rcon

import crypto.sha256
import crypto.subtle
import net
import sync
import sync.stdatomic
import time

// max_tracked_peers caps the failed login table so a sweep across many
// addresses cannot grow it without bound.
const max_tracked_peers = 4096

// Handler runs what an authenticated client asks for. Both methods are called
// from connection threads, several at a time.
pub interface Handler {
mut:
	// execute runs command for the client at remote and returns its output.
	execute(remote string, command string) string
	// notice reports a login, a rejected login or a dropped client.
	notice(message string)
}

@[params]
pub struct Config {
pub:
	address  string
	password string
	// max_connections bounds the clients served at once, logged in or not.
	max_connections int = 4
	// auth_timeout is how long a client has to log in after connecting.
	auth_timeout time.Duration = 10 * time.second
	// idle_timeout drops a logged in client that stops sending commands.
	idle_timeout time.Duration = 10 * time.minute
	// max_auth_failures wrong passwords from one address lock it out for lockout.
	max_auth_failures int           = 5
	lockout           time.Duration = 5 * time.minute
}

struct FailedLogins {
mut:
	count int
	last  time.Time
}

// Listener accepts RCON clients on one TCP address and hands their commands to
// a Handler once they have logged in.
@[heap]
pub struct Listener {
	config          Config
	password_digest []u8
mut:
	socket  &net.TcpListener
	handler Handler
	running &stdatomic.AtomicVal[bool] = stdatomic.new_atomic[bool](false)
	mutex   &sync.Mutex                = sync.new_mutex()
	conns   map[int]&net.TcpConn
	next_id int
	failed  map[string]FailedLogins
	done    &sync.WaitGroup = sync.new_waitgroup()
}

// listen binds config.address. It refuses an empty password: there is no
// default one to fall back on.
pub fn listen(config Config, handler Handler) !&Listener {
	if config.password == '' {
		return error('rcon needs a password')
	}
	family := if config.address.starts_with('[') { net.AddrFamily.ip6 } else { net.AddrFamily.ip }
	mut socket := net.listen_tcp(family, config.address)!
	socket.set_accept_timeout(time.second)
	mut l := &Listener{
		config:          config
		password_digest: sha256.sum(config.password.bytes())
		socket:          socket
		handler:         handler
	}
	l.running.store(true)
	return l
}

// addr is the address the listener ended up bound to.
pub fn (l &Listener) addr() !net.Addr {
	return l.socket.addr()
}

// serve accepts clients until close is called. It blocks, so run it on its own thread.
pub fn (mut l Listener) serve() {
	for l.running.load() {
		mut conn := l.socket.accept() or { continue }
		ip := conn.peer_ip() or { '?' }
		if l.locked_out(ip) {
			conn.close() or {}
			continue
		}
		id := l.track(conn) or {
			l.handler.notice('Rejecting RCON client ${ip}: already serving ${l.config.max_connections}')
			conn.close() or {}
			continue
		}
		spawn l.serve_conn(mut conn, id, ip)
	}
}

// close stops accepting, drops every client and waits for their threads to end.
pub fn (mut l Listener) close() {
	if !l.running.load() {
		return
	}
	l.running.store(false)
	l.socket.close() or {}
	l.mutex.lock()
	for _, mut conn in l.conns {
		conn.close() or {}
	}
	l.mutex.unlock()
	l.done.wait()
}

fn (mut l Listener) track(conn &net.TcpConn) ?int {
	l.mutex.lock()
	defer {
		l.mutex.unlock()
	}
	if !l.running.load() || l.conns.len >= l.config.max_connections {
		return none
	}
	l.done.add(1)
	l.next_id++
	l.conns[l.next_id] = conn
	return l.next_id
}

fn (mut l Listener) untrack(id int) {
	l.mutex.lock()
	l.conns.delete(id)
	l.mutex.unlock()
}

fn (mut l Listener) serve_conn(mut conn net.TcpConn, id int, ip string) {
	defer {
		conn.close() or {}
		l.untrack(id)
		l.done.done()
	}
	conn.set_read_timeout(l.config.auth_timeout)
	conn.set_write_timeout(l.config.auth_timeout)
	login := read_packet(mut conn) or { return }
	if login.typ != type_auth {
		return
	}
	if !l.password_matches(login.body) {
		l.record_failure(ip)
		l.handler.notice('RCON client ${ip} failed to log in')
		conn.write(encode(Packet{ id: auth_failed_id, typ: type_auth_response })) or {}
		return
	}
	l.clear_failures(ip)
	conn.write(encode(Packet{ id: login.id, typ: type_auth_response })) or { return }
	l.handler.notice('RCON client ${ip} logged in')
	conn.set_read_timeout(l.config.idle_timeout)
	for l.running.load() {
		request := read_packet(mut conn) or { break }
		if request.typ != type_command {
			continue
		}
		output := l.handler.execute(ip, request.body)
		for part in split_body(output) {
			conn.write(encode(Packet{ id: request.id, typ: type_response, body: part })) or { return }
		}
	}
	l.handler.notice('RCON client ${ip} disconnected')
}

fn (l &Listener) password_matches(attempt string) bool {
	return subtle.constant_time_compare(sha256.sum(attempt.bytes()), l.password_digest) == 1
}

fn (mut l Listener) locked_out(ip string) bool {
	l.mutex.lock()
	defer {
		l.mutex.unlock()
	}
	entry := l.failed[ip] or { return false }
	if time.now() - entry.last >= l.config.lockout {
		l.failed.delete(ip)
		return false
	}
	return entry.count >= l.config.max_auth_failures
}

fn (mut l Listener) record_failure(ip string) {
	l.mutex.lock()
	defer {
		l.mutex.unlock()
	}
	now := time.now()
	if ip !in l.failed && l.failed.len >= max_tracked_peers {
		l.prune_failures(now)
	}
	mut entry := l.failed[ip] or { FailedLogins{} }
	entry.count++
	entry.last = now
	l.failed[ip] = entry
}

fn (mut l Listener) prune_failures(now time.Time) {
	mut expired := []string{}
	for ip, entry in l.failed {
		if now - entry.last >= l.config.lockout {
			expired << ip
		}
	}
	for ip in expired {
		l.failed.delete(ip)
	}
	// every entry is live, so this is a sweep from more addresses than the table
	// holds and keeping any particular one of them buys nothing
	if l.failed.len >= max_tracked_peers {
		l.failed.clear()
	}
}

fn (mut l Listener) clear_failures(ip string) {
	l.mutex.lock()
	l.failed.delete(ip)
	l.mutex.unlock()
}

fn read_packet(mut conn net.TcpConn) !Packet {
	mut prefix := []u8{len: 4}
	read_full(mut conn, mut prefix)!
	mut payload := []u8{len: payload_size(prefix)!}
	read_full(mut conn, mut payload)!
	return decode_payload(payload)!
}

fn read_full(mut conn net.TcpConn, mut buf []u8) ! {
	mut got := 0
	for got < buf.len {
		n := conn.read_ptr(unsafe { &buf[got] }, buf.len - got)!
		if n <= 0 {
			return error('rcon client closed the connection')
		}
		got += n
	}
}
