module server

import crypto.ecdsa
import net
import os
import sync
import time
import server.network

// CloseCount is shared with the listeners a test builds, so a test can see one
// being closed.
struct CloseCount {
mut:
	n int
}

// FakeListener is a listener that binds nothing and accepts nobody. A test only
// needs it to exist and to say when it was closed.
struct FakeListener {
mut:
	closes &CloseCount
}

fn (mut l FakeListener) accept(timeout time.Duration) !network.Wire {
	time.sleep(5 * time.millisecond)
	return error('no client arrived')
}

fn (mut l FakeListener) announce(online int) {}

fn (l &FakeListener) addr() string {
	return 'fake'
}

fn (mut l FakeListener) close() {
	l.closes.n++
}

fn binds(closes &CloseCount) network.ListenerFn {
	return fn [closes] (mut ctx network.ListenerContext) !network.Listener {
		return &FakeListener{
			closes: unsafe { closes }
		}
	}
}

fn refuses_to_bind() network.ListenerFn {
	return fn (mut ctx network.ListenerContext) !network.Listener {
		return error('this transport could not bind')
	}
}

// unverified keeps these tests from asking Minecraft's authorization service
// for anything.
const unverified = network.LoginConfig{
	allow_unverified: true
}

fn test_a_listener_that_cant_bind_closes_ones_already_bound() {
	mut closes := &CloseCount{}
	if _ := new(Config{
		listeners: [binds(closes), refuses_to_bind(), binds(closes)]
		login:     unverified
	})
	{
		assert false, 'a server started with a listener that could not bind'
	}
	assert closes.n == 1, 'the listener bound before the failure was not closed'
}

// BlockingWire is a client that connects and then says nothing, which is where
// a connection spends its time while it is logging in.
struct BlockingWire {
mut:
	unblock chan bool   = chan bool{}
	guard   &sync.Mutex = sync.new_mutex()
	reading bool
	closed  bool
}

fn (mut w BlockingWire) read_message() ![]u8 {
	w.guard.lock()
	w.reading = true
	w.guard.unlock()
	_ := <-w.unblock or { return error('the connection was closed') }
	return error('the connection was closed')
}

fn (mut w BlockingWire) write_message(b []u8) ! {
	if w.is_closed() {
		return error('the connection was closed')
	}
}

fn (mut w BlockingWire) remote() string {
	return 'blocking'
}

fn (mut w BlockingWire) public_key() ?ecdsa.PublicKey {
	return none
}

fn (mut w BlockingWire) buffered_amount() u64 {
	return 0
}

fn (mut w BlockingWire) close() {
	w.guard.lock()
	defer {
		w.guard.unlock()
	}
	if w.closed {
		return
	}
	w.closed = true
	w.unblock.close()
}

fn (mut w BlockingWire) is_closed() bool {
	w.guard.lock()
	defer {
		w.guard.unlock()
	}
	return w.closed
}

fn (mut w BlockingWire) is_reading() bool {
	w.guard.lock()
	defer {
		w.guard.unlock()
	}
	return w.reading
}

// OneClientListener hands out one wire and nothing after it.
struct OneClientListener {
mut:
	wire  &BlockingWire
	given bool
}

fn (mut l OneClientListener) accept(timeout time.Duration) !network.Wire {
	if l.given {
		time.sleep(5 * time.millisecond)
		return error('no client arrived')
	}
	l.given = true
	return l.wire
}

fn (mut l OneClientListener) announce(online int) {}

fn (l &OneClientListener) addr() string {
	return 'one'
}

fn (mut l OneClientListener) close() {}

fn gives(wire &BlockingWire) network.ListenerFn {
	return fn [wire] (mut ctx network.ListenerContext) !network.Listener {
		return &OneClientListener{
			wire: unsafe { wire }
		}
	}
}

fn test_closing_ends_a_connection_that_is_still_logging_in() {
	mut wire := &BlockingWire{}
	mut srv := new(Config{
		listeners: [gives(wire)]
		login:     unverified
	}) or { panic(err) }
	mut running := spawn srv.run()
	for _ in 0 .. 400 {
		if wire.is_reading() {
			break
		}
		time.sleep(5 * time.millisecond)
	}
	assert wire.is_reading(), 'the client was never read from'
	assert srv.player_count() == 1

	srv.close()
	assert wire.is_closed(), 'a connection still logging in was left open'
	assert srv.conns.len == 0, 'close returned while a client was still being handled'
	// run returns once the server is down, the last thing close does.
	running.wait()
}

fn test_a_client_stalled_at_spawn_gives_its_slot_back() {
	mut srv := new(Config{
		listeners: [binds(&CloseCount{})]
		login:     unverified
	})!
	mut wire := &BlockingWire{}
	mut handlers := sync.new_waitgroup()
	defer {
		wire.close()
		handlers.wait()
		srv.close()
	}
	assert srv.spawn_timeout == 60 * time.second
	srv.spawn_timeout = 100 * time.millisecond
	assert srv.listener_context.reserve_slot()
	mut client := network.Client{
		conn: network.new_conn(mut wire)
	}
	cid := srv.add_conn(mut client.conn) or { panic('server refused the client') }
	handlers.add(1)
	spawn srv.admit(cid, client, mut handlers)
	for _ in 0 .. 400 {
		if srv.player_count() == 0 {
			break
		}
		time.sleep(5 * time.millisecond)
	}
	assert wire.is_reading(), 'the client never reached the spawn read'
	assert wire.is_closed(), 'the stalled client was left connected'
	assert srv.player_count() == 0
	assert srv.conns.len == 0
}

fn test_failed_start_frees_the_media_port() {
	mut probe := net.listen_udp('127.0.0.1:0') or { panic(err) }
	port := probe.sock.address() or { panic(err) }.port() or { panic(err) }
	probe.close() or {}
	if _ := new(Config{
		listeners:  [network.nethernet(network.NetherNetConfig{
			address:       '127.0.0.1'
			port:          0
			identity_file: os.join_path(os.vtmp_dir(), 'vedrock_media_test.pem')
		}), refuses_to_bind()]
		media_port: port
		login:      unverified
	})
	{
		assert false, 'a server started with a listener that could not bind'
	}

	mut ctx := network.ListenerContext{
		media_port: port
	}
	ctx.media() or {
		assert false, 'the media port was left bound: ${err}'
		return
	}
	ctx.close()
}

fn test_logins_of_one_account_arriving_together_get_in_once() {
	mut srv := new(Config{
		listeners: [binds(&CloseCount{})]
		login:     unverified
	}) or { panic(err) }
	defer {
		srv.close()
	}
	mut claims := []thread bool{}
	for _ in 0 .. 8 {
		claims << spawn srv.claim_player('00000000-0000-0000-0000-000000000001', 'Alex')
	}
	assert claims.wait().filter(it).len == 1
	assert srv.status().players == ['Alex']
}
