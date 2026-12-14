// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/vendor/golang.org/x/net/quic/endpoint.go
module quic

import context
import crypto.rand
import errors
import net
import net.netip
import sync
import sync.atomic
import time

// An Endpoint handles QUIC traffic on a network address.
// It can accept inbound connections or create outbound ones.
// Multiple tasks may invoke methods on an Endpoint simultaneously.
export struct Endpoint {
    listen_config: &Config,
    packet_conn: PacketConn,
    test_hooks: EndpointTestHooks,
    reset_gen: StatelessResetTokenGenerator,
    retry: RetryState,
    accept_queue: Queue<&Conn>,
    conns_map: ConnsMap,
    conns_mu: sync::Mutex,
    conns: {&Conn: struct {}},
    closing: boolean,
    closec: Channel<struct {}>,
}

interface EndpointTestHooks {
    private function new_conn(c: &Conn, cids: NewServerConnIDs)
}

// A packetConn is the interface to sending and receiving UDP packets.
interface PacketConn {
    function close() -> Error
    function local_addr() -> netip::AddrPort
    function read(f: (&Datagram) -> unit)
    function write(_: Datagram) -> Error
}

// listen listens on a local network address.
// The config is used to for connections accepted by the endpoint.
// If the config is nil, the endpoint will not accept connections.
export function listen(network: string, address: string, listen_config: &Config) -> (&Endpoint, Error) {
    if listen_config != nil and listen_config.tls_config == nil {
        return (nil, errors::new("TLSConfig is not set"))
    }
    let (a, mutable err) = net::resolve_udp_addr(network, address)
    if err != nil {
        return (nil, err)
    }
    let mutable udp_conn: &net::UDPConn = nil
    (udp_conn, err) = net::listen_udp(network, a)
    if err != nil {
        return (nil, err)
    }
    let mutable pc: &NetUDPConn = nil
    (pc, err) = new_net_udp_conn(udp_conn)
    if err != nil {
        return (nil, err)
    }
    return new_endpoint_inner(pc, listen_config, nil)
}

// new_endpoint creates an endpoint using a net.PacketConn as the underlying transport.
// If the PacketConn is not a *net.UDPConn, the endpoint may be slower and lack
// access to some features of the network.
export function new_endpoint(conn: net::PacketConn, config: &Config) -> (&Endpoint, Error) {
    let mutable pc: PacketConn = nil
    let mutable err: Error = nil
    {
        let conn = conn
        when conn is {
            &net::UDPConn as conn => {
                (pc, err) = new_net_udp_conn(conn)
            }
            _ => {
                (pc, err) = new_net_packet_conn(conn)
            }
        }
    }
    if err != nil {
        return (nil, err)
    }
    return new_endpoint_inner(pc, config, nil)
}

function new_endpoint_inner(pc: PacketConn, config: &Config, hooks: EndpointTestHooks) -> (&Endpoint, Error) {
    let mutable e = &Endpoint {
        listen_config: config,
        packet_conn: pc,
        test_hooks: hooks,
        conns: ({&Conn: struct {}})::new(),
        accept_queue: new_queue<&Conn>(),
        closec: Channel<struct {}>::new(),
    }
    let mutable stateless_reset_key: [byte; 32] = ([byte; 32])::zero()
    if config != nil {
        stateless_reset_key = config.stateless_reset_key
    }
    e.reset_gen.init(stateless_reset_key)
    e.conns_map.init()
    if config != nil and config.require_address_validation {
        {
            let err = e.retry.init()
            if err != nil {
                return (nil, err)
            }
        }
    }
    concurrently { e.listen() }
    return (e, nil)
}

// Endpoint.local_addr returns the local network address.
export function (e: &Endpoint).local_addr() -> netip::AddrPort {
    return e.packet_conn.local_addr()
}

// Endpoint.close closes the Endpoint.
// Any blocked operations on the Endpoint or associated Conns and Stream will be unblocked
// and return errors.
// Close aborts every open connection.
// Data in stream read and write buffers is discarded.
// It waits for the peers of any open connection to acknowledge the connection has been closed.
export function (mutable e: &Endpoint).close(ctx: context::Context) -> Error {
    e.accept_queue.close(errors::new("endpoint closed"))
    let mutable conns: [&Conn] = nil
    e.conns_mu.lock()
    if not e.closing {
        e.closing = true
        for c in e.conns.keys() {
            conns = conns.appending(c)
        }
        if e.conns.length() == 0 {
            e.packet_conn.close()
        }
    }
    e.conns_mu.unlock()
    for c in conns {
        c.abort(LocalTransportError { code: ERR_NO })
    }
    wait race {
        e.closec.receive() => {
        }
        ctx.done().receive() => {
            for c in conns {
                c.exit()
            }
            return ctx.err()
        }
    }
    return nil
}

// Endpoint.accept waits for and returns the next connection.
export function (mutable e: &Endpoint).accept(ctx: context::Context) -> (&Conn, Error) {
    return e.accept_queue.get(ctx)
}

// Endpoint.dial creates and returns a connection to a network address.
// The config cannot be nil.
export function (mutable e: &Endpoint).dial(ctx: context::Context, network: string, address: string, config: &Config) -> (&Conn, Error) {
    let (mutable u, mutable err) = net::resolve_udp_addr(network, address)
    if err != nil {
        return (nil, err)
    }
    let mutable addr = u.addr_port()
    addr = netip::addr_port_from(addr.addr().unmap(), addr.port())
    let mutable c: &Conn = nil
    (c, err) = e.new_conn(time::now(), config, CLIENT_SIDE, NewServerConnIDs {}, address, addr)
    if err != nil {
        return (nil, err)
    }
    {
        let err = c.wait_ready(ctx)
        if err != nil {
            c.abort(nil)
            return (nil, err)
        }
    }
    return (c, nil)
}

function (mutable e: &Endpoint).new_conn(now: time::Time, config: &Config, side: ConnSide, cids: NewServerConnIDs, peer_hostname: string, peer_addr: netip::AddrPort) -> (&Conn, Error) {
    e.conns_mu.lock()
    defer e.conns_mu.unlock()
    if e.closing {
        return (nil, errors::new("endpoint closed"))
    }
    let (c, err) = new_conn(now, side, cids, peer_hostname, peer_addr, config, e)
    if err != nil {
        return (nil, err)
    }
    e.conns[c] = struct {}
    return (c, nil)
}

// Endpoint.server_conn_established is called by a conn when the handshake completes
// for an inbound (serverSide) connection.
function (mutable e: &Endpoint).server_conn_established(c: &Conn) {
    e.accept_queue.put(c)
}

// Endpoint.conn_drained is called by a conn when it leaves the draining state,
// either when the peer acknowledges connection closure or the drain timeout expires.
function (mutable e: &Endpoint).conn_drained(c: &Conn) {
    let mutable cids: [[byte]] = nil
    for i in 0..<c.conn_id_state.local.length() {
        cids = cids.appending(c.conn_id_state.local[i].cid)
    }
    let mutable tokens: [StatelessResetToken] = nil
    for i in 0..<c.conn_id_state.remote.length() {
        tokens = tokens.appending(c.conn_id_state.remote[i].reset_token)
    }
    e.conns_map.update_conn_i_ds(function(mutable conns: &ConnsMap) {
        for cid in cids {
            conns.retire_conn_id(c, cid)
        }
        for token in tokens {
            conns.retire_reset_token(c, token)
        }
    })
    e.conns_mu.lock()
    defer e.conns_mu.unlock()
    e.conns.remove(c)
    if e.closing and e.conns.length() == 0 {
        e.packet_conn.close()
    }
}

function (mutable e: &Endpoint).listen() {
    defer e.closec.close()
    e.packet_conn.read(function(m: &Datagram) {
        if e.conns_map.update_needed.load() {
            e.conns_map.apply_updates()
        }
        e.handle_datagram(m)
    })
}

function (mutable e: &Endpoint).handle_datagram(mutable m: &Datagram) {
    let (dst_conn_id, ok) = dst_conn_id_for_datagram(m.b)
    if not ok {
        m.recycle()
        return
    }
    let mutable c = e.conns_map.by_conn_id[dst_conn_id as string]
    if c == nil {
        e.handle_unknown_destination_datagram(m)
        return
    }
    c.send_msg(m)
}

function (mutable e: &Endpoint).handle_unknown_destination_datagram(mutable m: &Datagram) {
    defer function() {
        if m != nil {
            m.recycle()
        }
    }()
    const MINIMUM_VALID_PACKET_SIZE = 21
    if m.b.length() < MINIMUM_VALID_PACKET_SIZE {
        return
    }
    let now = time::now()
    let token: StatelessResetToken = StatelessResetToken::zero()
    token[..].copy_from(m.b[m.b.length() - token.length()..])
    {
        let mutable c = e.conns_map.by_reset_token[token]
        if c != nil {
            c.send_msg(function(now: time::Time, mutable c: &Conn) {
                c.handle_stateless_reset(now, token)
            })
            return
        }
    }
    if not is_long_header(m.b[0]) {
        e.maybe_send_stateless_reset(m.b, m.peer_addr)
        return
    }
    let (p, ok) = parse_generic_long_header_packet(m.b)
    if not ok or m.b.length() < PADDED_INITIAL_DATAGRAM_SIZE {
        return
    }
    when p.version is {
        QUIC_VERSION1 => {
        }
        0 => {
            return
        }
        _ => {
            e.send_version_negotiation(p, m.peer_addr)
            return
        }
    }
    if get_packet_type(m.b) != PACKET_TYPE_INITIAL {
        return
    }
    if e.listen_config == nil {
        return
    }
    if p.src_conn_id.length() > MAX_CONN_ID_LEN or p.dst_conn_id.length() > MAX_CONN_ID_LEN {
        return
    }
    let mutable cids = NewServerConnIDs { src_conn_id: p.src_conn_id, dst_conn_id: p.dst_conn_id }
    if e.listen_config.require_address_validation {
        let mutable ok: boolean = false
        cids.retry_src_conn_id = p.dst_conn_id
        (cids.original_dst_conn_id, ok) = e.validate_initial_address(now, p, m.peer_addr)
        if not ok {
            return
        }
    } else {
        cids.original_dst_conn_id = p.dst_conn_id
    }
    let mutable err: Error = nil
    let mutable c: &Conn = nil
    (c, err) = e.new_conn(now, e.listen_config, SERVER_SIDE, cids, "", m.peer_addr)
    if err != nil {
        return
    }
    c.send_msg(m)
    m = nil
}

function (mutable e: &Endpoint).maybe_send_stateless_reset(mutable b: [byte], peer_addr: netip::AddrPort) {
    if not e.reset_gen.can_reset {
        return
    }
    if b.length() < 1 + CONN_ID_LEN + 1 + 1 + 16 {
        return
    }
    let cid = b[1..][..<CONN_ID_LEN]
    let token = e.reset_gen.token_for_conn_id(cid)
    let size = min(b.length() - 1, 42)
    b = b[..<size]
    rand::read(b[..<b.length() - STATELESS_RESET_TOKEN_LEN])
    b[0] &= ~(HEADER_FORM_LONG as byte)
    b[0] |= FIXED_BIT
    b[b.length() - STATELESS_RESET_TOKEN_LEN..].copy_from(token[..])
    e.send_datagram(Datagram { b: b, peer_addr: peer_addr })
}

function (mutable e: &Endpoint).send_version_negotiation(p: GenericLongPacket, peer_addr: netip::AddrPort) {
    let mutable m = new_datagram()
    m.b = append_version_negotiation(m.b[..<0], p.src_conn_id, p.dst_conn_id, QUIC_VERSION1)
    m.peer_addr = peer_addr
    e.send_datagram(*m)
    m.recycle()
}

function (mutable e: &Endpoint).send_connection_close(in: GenericLongPacket, peer_addr: netip::AddrPort, code: TransportError) {
    let keys = initial_keys(in.dst_conn_id, SERVER_SIDE)
    let mutable w = PacketWriter {}
    let p = LongPacket {
        ptype: PACKET_TYPE_INITIAL,
        version: QUIC_VERSION1,
        num: 0,
        dst_conn_id: in.src_conn_id,
        src_conn_id: in.dst_conn_id,
    }
    const PNUM_MAX_ACKED = 0
    w.reset(PADDED_INITIAL_DATAGRAM_SIZE)
    w.start_protected_long_header_packet(PNUM_MAX_ACKED, p)
    w.append_connection_close_transport_frame(code, 0, "")
    w.finish_protected_long_header_packet(PNUM_MAX_ACKED, keys.w, p)
    let buf = w.datagram()
    if buf.length() == 0 {
        return
    }
    e.send_datagram(Datagram { b: buf, peer_addr: peer_addr })
}

function (e: &Endpoint).send_datagram(dgram: Datagram) -> Error {
    return e.packet_conn.write(dgram)
}

// A connsMap is an endpoint's mapping of conn ids and reset tokens to conns.
struct ConnsMap {
    by_conn_id: {string: &Conn},
    by_reset_token: {StatelessResetToken: &Conn},
    update_mu: sync::Mutex,
    update_needed: atomic::Bool,
    updates: [(&ConnsMap) -> unit],
}

function (mutable m: &ConnsMap).init() {
    m.by_conn_id = ({string: &Conn})::new()
    m.by_reset_token = ({StatelessResetToken: &Conn})::new()
}

function (mutable m: &ConnsMap).add_conn_id(c: &Conn, cid: [byte]) {
    m.by_conn_id[cid as string] = c
}

function (m: &ConnsMap).retire_conn_id(c: &Conn, cid: [byte]) {
    m.by_conn_id.remove(cid as string)
}

function (mutable m: &ConnsMap).add_reset_token(c: &Conn, token: StatelessResetToken) {
    m.by_reset_token[token] = c
}

function (m: &ConnsMap).retire_reset_token(c: &Conn, token: StatelessResetToken) {
    m.by_reset_token.remove(token)
}

function (mutable m: &ConnsMap).update_conn_i_ds(f: (&ConnsMap) -> unit) {
    m.update_mu.lock()
    defer m.update_mu.unlock()
    m.updates = m.updates.appending(f)
    m.update_needed.store(true)
}

// ConnsMap.apply_updates is called by the datagram receive loop to update its connection ID map.
function (mutable m: &ConnsMap).apply_updates() {
    m.update_mu.lock()
    defer m.update_mu.unlock()
    for f in m.updates {
        f(m)
    }
    m.updates.clear()
    m.updates = m.updates[..<0]
    m.update_needed.store(false)
}
