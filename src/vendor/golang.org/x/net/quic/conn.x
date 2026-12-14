// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/vendor/golang.org/x/net/quic/conn.go
module quic

import context
import crypto.rand as cryptorand
import crypto.tls
import errors
import fmt
import log.slog
import math.rand.v2 as rand
import net.netip
import time

// A Conn is a QUIC connection.
// Multiple tasks may invoke methods on a Conn simultaneously.
export struct Conn {
    side: ConnSide,
    endpoint: &Endpoint,
    config: &Config,
    test_hooks: ConnTestHooks,
    peer_addr: netip::AddrPort,
    local_addr_field: netip::AddrPort,
    prng: &rand::Rand,
    msgc: Channel<any>,
    donec: Channel<struct {}>,
    w: PacketWriter,
    acks: [AckState; NUMBER_SPACE_COUNT],
    lifetime: LifetimeState,
    idle: IdleState,
    conn_id_state: ConnIDState,
    loss: LossState,
    streams: StreamsState,
    path: PathState,
    skip: SkipState,
    keys_initial: FixedKeyPair,
    keys_handshake: FixedKeyPair,
    keys_app_data: UpdatingKeyPair,
    crypto: [CryptoStream; NUMBER_SPACE_COUNT],
    tls: &tls::QUICConn,
    retry_token: [byte],
    handshake_confirmed: SentVal,
    peer_ack_delay_exponent: int8,
    test_send_ping_space: NumberSpace,
    test_send_ping: SentVal,
    log: &slog::Logger,
}

// ConnTestHooks override conn behavior in tests.
interface ConnTestHooks {
    private function init(first: boolean)
    private function handle_tls_event(_: tls::QUICEvent)
    private function new_conn_id(seq: int64) -> ([byte], Error)
}

// NewServerConnIDs is connection IDs associated with a new server connection.
struct NewServerConnIDs {
    src_conn_id: [byte],
    dst_conn_id: [byte],
    original_dst_conn_id: [byte],
    retry_src_conn_id: [byte],
}

function new_conn(now: time::Time, side: ConnSide, cids: NewServerConnIDs, peer_hostname: string, peer_addr: netip::AddrPort, mutable config: &Config, e: &Endpoint) -> (&Conn, Error) {
    let conn: &Conn = nil
    let mutable c = &Conn {
        side: side,
        endpoint: e,
        config: config,
        peer_addr: unmap_addr_port(peer_addr),
        donec: Channel<struct {}>::new(),
        peer_ack_delay_exponent: -1,
    }
    defer function() {
        if conn == nil {
            c.donec.close()
        }
    }()
    c.msgc = Channel<any>::new(1)
    if e.test_hooks != nil {
        e.test_hooks.new_conn(c, cids)
    }
    let mutable initial_conn_id: [byte] = nil
    if c.side == CLIENT_SIDE {
        {
            let err = c.conn_id_state.init_client(c)
            if err != nil {
                return (nil, err)
            }
        }
        (initial_conn_id, _) = c.conn_id_state.dst_conn_id()
    } else {
        initial_conn_id = cids.original_dst_conn_id
        if cids.retry_src_conn_id != nil {
            initial_conn_id = cids.retry_src_conn_id
        }
        {
            let err = c.conn_id_state.init_server(c, cids)
            if err != nil {
                return (nil, err)
            }
        }
    }
    let seed: [byte; 32] = ([byte; 32])::zero()
    {
        let (_, err) = cryptorand::read(seed[..])
        if err != nil {
            panic(err)
        }
    }
    c.prng = rand::new(rand::new_cha_cha8(seed))
    c.log_connection_started(cids.original_dst_conn_id, peer_addr)
    c.keys_app_data.init()
    c.loss.init(c.side, SMALLEST_MAX_DATAGRAM_SIZE, now)
    c.streams_init()
    c.lifetime_init()
    c.restart_idle_timer(now)
    c.skip.init(c)
    {
        let err = c.start_tls(now, initial_conn_id, peer_hostname, TransportParameters {
            initial_src_conn_id: c.conn_id_state.src_conn_id(),
            original_dst_conn_id: cids.original_dst_conn_id,
            retry_src_conn_id: cids.retry_src_conn_id,
            ack_delay_exponent: ACK_DELAY_EXPONENT,
            max_udp_payload_size: MAX_UDP_PAYLOAD_SIZE,
            max_ack_delay: MAX_ACK_DELAY,
            disable_active_migration: true,
            initial_max_data: config.max_conn_read_buffer_size_inner(),
            initial_max_stream_data_bidi_local: config.max_stream_read_buffer_size_inner(),
            initial_max_stream_data_bidi_remote: config.max_stream_read_buffer_size_inner(),
            initial_max_stream_data_uni: config.max_stream_read_buffer_size_inner(),
            initial_max_streams_bidi: c.streams.remote_limit[BIDI_STREAM].max,
            initial_max_streams_uni: c.streams.remote_limit[UNI_STREAM].max,
            active_conn_id_limit: ACTIVE_CONN_ID_LIMIT,
        })
        if err != nil {
            return (nil, err)
        }
    }
    if c.test_hooks != nil {
        c.test_hooks.init(true)
    }
    concurrently { c.loop(now) }
    return (c, nil)
}

export function (c: &Conn).string() -> string {
    return fmt::sprintf("quic.Conn(%v,->%v)", c.side, c.peer_addr)
}

// Conn.local_addr returns the local network address, if known.
export function (c: &Conn).local_addr() -> netip::AddrPort {
    return c.local_addr_field
}

// Conn.remote_addr returns the remote network address, if known.
export function (c: &Conn).remote_addr() -> netip::AddrPort {
    return c.peer_addr
}

// Conn.connection_state returns basic TLS details about the connection.
export function (mutable c: &Conn).connection_state() -> tls::ConnectionState {
    return c.tls.connection_state()
}

// Conn.confirm_handshake is called when the handshake is confirmed.
// https://www.rfc-editor.org/rfc/rfc9001#section-4.1.2
function (mutable c: &Conn).confirm_handshake(now: time::Time) {
    if c.handshake_confirmed.is_set() {
        return
    }
    if c.side == SERVER_SIDE {
        c.handshake_confirmed.set_unsent()
        c.endpoint.server_conn_established(c)
    } else {
        c.handshake_confirmed.set_received()
    }
    c.restart_idle_timer(now)
    c.loss.confirm_handshake()
    c.discard_keys(now, HANDSHAKE_SPACE)
}

// Conn.discard_keys discards unused packet protection keys.
// https://www.rfc-editor.org/rfc/rfc9001#section-4.9
function (mutable c: &Conn).discard_keys(now: time::Time, space: NumberSpace) {
    {
        let err = c.crypto[space].discard_keys()
        if err != nil {
            c.abort_inner(now, err)
        }
    }
    when space is {
        INITIAL_SPACE => {
            c.keys_initial.discard()
        }
        HANDSHAKE_SPACE => {
            c.keys_handshake.discard()
        }
    }
    c.loss.discard_keys(now, c.log, space)
}

// Conn.receive_transport_parameters applies transport parameters sent by the peer.
function (mutable c: &Conn).receive_transport_parameters(p: TransportParameters) -> Error {
    let is_retry = c.retry_token != nil
    {
        let err = c.conn_id_state.validate_transport_parameters(c, is_retry, p)
        if err != nil {
            return err
        }
    }
    c.streams.outflow.set_max_data(p.initial_max_data)
    c.streams.local_limit[BIDI_STREAM].set_max(p.initial_max_streams_bidi)
    c.streams.local_limit[UNI_STREAM].set_max(p.initial_max_streams_uni)
    c.streams.peer_initial_max_stream_data_bidi_local = p.initial_max_stream_data_bidi_local
    c.streams.peer_initial_max_stream_data_remote[BIDI_STREAM] = p.initial_max_stream_data_bidi_remote
    c.streams.peer_initial_max_stream_data_remote[UNI_STREAM] = p.initial_max_stream_data_uni
    c.receive_peer_max_idle_timeout(p.max_idle_timeout)
    c.peer_ack_delay_exponent = p.ack_delay_exponent
    c.loss.set_max_ack_delay(p.max_ack_delay)
    {
        let err = c.conn_id_state.set_peer_active_conn_id_limit(c, p.active_conn_id_limit)
        if err != nil {
            return err
        }
    }
    if p.preferred_addr_conn_id != nil {
        let seq: int64 = 1
        let retire_prior_to: int64 = 0
        let reset_token: [byte; 16] = ([byte; 16])::zero()
        reset_token[..].copy_from(p.preferred_addr_reset_token)
        {
            let err = c.conn_id_state.handle_new_conn_id(c, seq, retire_prior_to, p.preferred_addr_conn_id, reset_token)
            if err != nil {
                return err
            }
        }
    }
    return nil
}

struct TimerEvent {}

struct WakeEvent {}

let err_idle_timeout = errors::new("idle timeout")

// Conn.loop is the connection main loop.
// Except where otherwise noted, all connection state is owned by the loop task.
// The loop processes messages from c.msgc and timer events.
// Other tasks may examine or modify conn state by sending the loop funcs to execute.
function (mutable c: &Conn).loop(mutable now: time::Time) {
    defer c.cleanup()
    let mutable last_timeout = time::Time {}
    let mutable timer = time::after_func(1 * time::HOUR, function() {
        c.send_msg(TimerEvent {})
    })
    defer timer.stop()
    while c.lifetime.state != CONN_STATE_DONE {
        let send_timeout = c.maybe_send(now)
        let mutable next_timeout = send_timeout
        next_timeout = first_time(next_timeout, c.idle.next_timeout)
        if c.is_alive() {
            next_timeout = first_time(next_timeout, c.loss.timer)
            next_timeout = first_time(next_timeout, c.acks[APP_DATA_SPACE].next_ack)
        } else {
            next_timeout = first_time(next_timeout, c.lifetime.drain_end_time)
        }
        let mutable m: any = nil
        if not next_timeout.is_zero() and next_timeout.before(now) {
            now = time::now()
            m = TimerEvent {}
        } else {
            if not next_timeout.equal(last_timeout) and not next_timeout.is_zero() {
                timer.reset(next_timeout.sub(now))
                last_timeout = next_timeout
            }
            m = c.msgc.receive()
            now = time::now()
        }
        {
            let m = m
            when m is {
                &Datagram as m => {
                    if not c.handle_datagram(now, m) {
                        if c.log_enabled(Q_LOG_LEVEL_PACKET) {
                            c.log_packet_dropped(m)
                        }
                    }
                    m.recycle()
                }
                TimerEvent => {
                    if c.idle_advance(now) {
                        c.abort_immediately(now, err_idle_timeout)
                        return
                    }
                    c.loss.advance(now, c.handle_ack_or_loss)
                    if c.lifetime_advance(now) {
                        return
                    }
                }
                WakeEvent => {
                }
                (time::Time, &Conn) -> unit as m => {
                    m(now, c)
                }
                (time::Time, time::Time, &Conn) -> unit as m => {
                    m(now, next_timeout, c)
                }
                _ => {
                    panic(fmt::sprintf("quic: unrecognized conn message %T", m))
                }
            }
        }
    }
}

function (mutable c: &Conn).cleanup() {
    c.log_connection_closed()
    c.endpoint.conn_drained(c)
    c.tls.close()
    c.donec.close()
}

// Conn.send_msg sends a message to the conn's loop.
// It does not wait for the message to be processed.
// The conn may close before processing the message, in which case it is lost.
function (c: &Conn).send_msg(m: any) {
    wait race {
        c.msgc.send(m) => {
        }
        c.donec.receive() => {
        }
    }
}

// Conn.wake wakes up the conn's loop.
function (c: &Conn).wake() {
    wait race {
        c.msgc.send(WakeEvent {}) => {
        }
        _ => {
        }
    }
}

// Conn.run_on_loop executes a function within the conn's loop task.
function (mutable c: &Conn).run_on_loop(ctx: context::Context, f: (time::Time, &Conn) -> unit) -> Error {
    let donec = Channel<struct {}>::new()
    let msg = function(now: time::Time, c: &Conn) {
        defer donec.close()
        f(now, c)
    }
    c.send_msg(msg)
    wait race {
        donec.receive() => {
        }
        c.donec.receive() => {
            return errors::new("quic: connection closed")
        }
    }
    return nil
}

function (c: &Conn).wait_on_done(ctx: context::Context, ch: Channel<struct {}>) -> Error {
    wait race {
        ch.receive() => {
            return nil
        }
        _ => {
        }
    }
    wait race {
        ch.receive() => {
        }
        ctx.done().receive() => {
            return ctx.err()
        }
    }
    return nil
}

// first_time returns the earliest non-zero time, or zero if both times are zero.
function first_time(a: time::Time, b: time::Time) -> time::Time {
    when {
        a.is_zero() => {
            return b
        }
        b.is_zero() => {
            return a
        }
        a.before(b) => {
            return a
        }
        _ => {
            return b
        }
    }
}
