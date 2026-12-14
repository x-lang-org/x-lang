// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/vendor/golang.org/x/net/quic/conn_id.go
module quic

import bytes
import crypto.rand
import slices

// ConnIDState is a conn's connection IDs.
struct ConnIDState {
    local: [ConnID],
    remote: [RemoteConnID],
    next_local_seq: int64,
    peer_active_conn_id_limit: int64,
    retire_remote_prior_to: int64,
    remote_retiring: Rangeset<int64>,
    remote_retiring_sent: Rangeset<int64>,
    original_dst_conn_id: [byte],
    retry_src_conn_id: [byte],
    need_send: boolean,
}

// A connID is a connection ID and associated metadata.
struct ConnID {
    cid: [byte],
    seq: int64,
    send: SentVal,
}

// A remoteConnID is a connection ID and stateless reset token.
struct RemoteConnID {
    conn_id: ConnID,
    reset_token: StatelessResetToken,
}

function (mutable s: &ConnIDState).init_client(mutable c: &Conn) -> Error {
    let (locid, mutable err) = c.new_conn_id(0)
    if err != nil {
        return err
    }
    s.local = s.local.appending(ConnID { seq: 0, cid: locid })
    s.next_local_seq = 1
    c.endpoint.conns_map.update_conn_i_ds(function(mutable conns: &ConnsMap) {
        conns.add_conn_id(c, locid)
    })
    let mutable remid: [byte] = nil
    (remid, err) = c.new_conn_id(-1)
    if err != nil {
        return err
    }
    s.remote = s.remote.appending(RemoteConnID { conn_id: ConnID { seq: -1, cid: remid } })
    s.original_dst_conn_id = remid
    return nil
}

function (mutable s: &ConnIDState).init_server(mutable c: &Conn, cids: NewServerConnIDs) -> Error {
    let dst_conn_id = clone_bytes(cids.dst_conn_id)
    s.local = s.local.appending(ConnID { seq: -1, cid: dst_conn_id })
    let (locid, err) = c.new_conn_id(0)
    if err != nil {
        return err
    }
    s.local = s.local.appending(ConnID { seq: 0, cid: locid })
    s.next_local_seq = 1
    c.endpoint.conns_map.update_conn_i_ds(function(mutable conns: &ConnsMap) {
        conns.add_conn_id(c, dst_conn_id)
        conns.add_conn_id(c, locid)
    })
    s.remote = s.remote.appending(RemoteConnID { conn_id: ConnID { seq: 0, cid: clone_bytes(cids.src_conn_id) } })
    return nil
}

// ConnIDState.src_conn_id is the Source Connection ID to use in a sent packet.
function (s: &ConnIDState).src_conn_id() -> [byte] {
    if s.local[0].seq == -1 and s.local.length() > 1 {
        return s.local[1].cid
    }
    return s.local[0].cid
}

// ConnIDState.dst_conn_id is the Destination Connection ID to use in a sent packet.
function (s: &ConnIDState).dst_conn_id() -> ([byte], boolean) {
    for i in 0..<s.remote.length() {
        return (s.remote[i].conn_id.cid, true)
    }
    return (nil, false)
}

// ConnIDState.is_valid_stateless_reset_token reports whether the given reset token is
// associated with a non-retired connection ID which we have used.
function (s: &ConnIDState).is_valid_stateless_reset_token(reset_token: StatelessResetToken) -> boolean {
    if s.remote.length() == 0 {
        return false
    }
    return s.remote[0].reset_token == reset_token
}

// ConnIDState.set_peer_active_conn_id_limit sets the active_connection_id_limit
// transport parameter received from the peer.
function (mutable s: &ConnIDState).set_peer_active_conn_id_limit(c: &Conn, lim: int64) -> Error {
    s.peer_active_conn_id_limit = lim
    return s.issue_local_i_ds(c)
}

function (mutable s: &ConnIDState).issue_local_i_ds(mutable c: &Conn) -> Error {
    let mutable to_issue = min(s.peer_active_conn_id_limit as integer, MAX_PEER_ACTIVE_CONN_ID_LIMIT)
    for i in 0..<s.local.length() {
        if s.local[i].seq != -1 {
            to_issue -= 1
        }
    }
    let mutable new_i_ds: [[byte]] = nil
    while to_issue > 0 {
        let (cid, err) = c.new_conn_id(s.next_local_seq)
        if err != nil {
            return err
        }
        new_i_ds = new_i_ds.appending(cid)
        s.local = s.local.appending(ConnID { seq: s.next_local_seq, cid: cid })
        s.local[s.local.length() - 1].send.set_unsent()
        s.next_local_seq += 1
        s.need_send = true
        to_issue -= 1
    }
    c.endpoint.conns_map.update_conn_i_ds(function(mutable conns: &ConnsMap) {
        for cid in new_i_ds {
            conns.add_conn_id(c, cid)
        }
    })
    return nil
}

// ConnIDState.validate_transport_parameters verifies the original_destination_connection_id and
// initial_source_connection_id transport parameters match the expected values.
function (mutable s: &ConnIDState).validate_transport_parameters(mutable c: &Conn, is_retry: boolean, p: TransportParameters) -> Error {
    if not bytes::equal(s.original_dst_conn_id, p.original_dst_conn_id) {
        return LocalTransportError { code: ERR_TRANSPORT_PARAMETER, reason: "original_destination_connection_id mismatch" }
    }
    s.original_dst_conn_id = nil
    if not bytes::equal(p.retry_src_conn_id, s.retry_src_conn_id) {
        return LocalTransportError { code: ERR_TRANSPORT_PARAMETER, reason: "retry_source_connection_id mismatch" }
    }
    s.retry_src_conn_id = nil
    if s.remote.length() == 0 or s.remote[0].conn_id.seq != 0 {
        return LocalTransportError { code: ERR_INTERNAL, reason: "remote connection id missing" }
    }
    if not bytes::equal(p.initial_src_conn_id, s.remote[0].conn_id.cid) {
        return LocalTransportError { code: ERR_TRANSPORT_PARAMETER, reason: "initial_source_connection_id mismatch" }
    }
    if p.stateless_reset_token.length() > 0 {
        if c.side == SERVER_SIDE {
            return LocalTransportError { code: ERR_TRANSPORT_PARAMETER, reason: "client sent stateless_reset_token" }
        }
        let token = p.stateless_reset_token as StatelessResetToken
        s.remote[0].reset_token = token
        c.endpoint.conns_map.update_conn_i_ds(function(mutable conns: &ConnsMap) {
            conns.add_reset_token(c, token)
        })
    }
    return nil
}

// ConnIDState.handle_packet updates the connection ID state during the handshake
// (Initial and Handshake packets).
function (mutable s: &ConnIDState).handle_packet(mutable c: &Conn, ptype: PacketType, src_conn_id: [byte]) {
    when {
        ptype == PACKET_TYPE_INITIAL and c.side == CLIENT_SIDE => {
            if s.remote.length() == 1 and s.remote[0].conn_id.seq == -1 {
                s.remote[0] = RemoteConnID { conn_id: ConnID { seq: 0, cid: clone_bytes(src_conn_id) } }
            }
        }
        ptype == PACKET_TYPE_HANDSHAKE and c.side == SERVER_SIDE => {
            if s.local.length() > 0 and s.local[0].seq == -1 {
                let cid = s.local[0].cid
                c.endpoint.conns_map.update_conn_i_ds(function(mutable conns: &ConnsMap) {
                    conns.retire_conn_id(c, cid)
                })
                s.local = s.local[..<0].extend(s.local[1..])
            }
        }
    }
}

function (mutable s: &ConnIDState).handle_retry_packet(src_conn_id: [byte]) {
    if s.remote.length() != 1 or s.remote[0].conn_id.seq != -1 {
        panic("BUG: handling retry with non-transient remote conn id")
    }
    s.retry_src_conn_id = clone_bytes(src_conn_id)
    s.remote[0].conn_id.cid = s.retry_src_conn_id
}

function (mutable s: &ConnIDState).handle_new_conn_id(mutable c: &Conn, seq: int64, retire: int64, cid: [byte], reset_token: StatelessResetToken) -> Error {
    if s.remote[0].conn_id.cid.length() == 0 {
        return LocalTransportError { code: ERR_PROTOCOL_VIOLATION, reason: "NEW_CONNECTION_ID from peer with zero-length DCID" }
    }
    if seq < s.retire_remote_prior_to {
        return nil
    }
    if retire > s.retire_remote_prior_to {
        s.remote_retiring.add(s.retire_remote_prior_to, retire)
        s.retire_remote_prior_to = retire
        s.need_send = true
        s.remote = slices::delete_func(s.remote, function(rcid: RemoteConnID) -> boolean {
            return rcid.conn_id.seq < s.retire_remote_prior_to
        })
    }
    let mutable have = false
    for i in 0..<s.remote.length() {
        let rcid = &s.remote[i]
        if rcid.conn_id.seq == seq {
            if not bytes::equal(rcid.conn_id.cid, cid) {
                return LocalTransportError { code: ERR_PROTOCOL_VIOLATION, reason: "NEW_CONNECTION_ID does not match prior id" }
            }
            have = true
            break
        }
    }
    if not have {
        s.remote = s.remote.appending(RemoteConnID { conn_id: ConnID { seq: seq, cid: clone_bytes(cid) }, reset_token: reset_token })
        c.endpoint.conns_map.update_conn_i_ds(function(mutable conns: &ConnsMap) {
            conns.add_reset_token(c, reset_token)
        })
    }
    if s.remote.length() > ACTIVE_CONN_ID_LIMIT {
        return LocalTransportError { code: ERR_CONNECTION_ID_LIMIT, reason: "active_connection_id_limit exceeded" }
    }
    if s.remote_retiring.size() + s.remote_retiring_sent.size() > 3 * ACTIVE_CONN_ID_LIMIT {
        return LocalTransportError { code: ERR_CONNECTION_ID_LIMIT, reason: "too many unacknowledged retired connection ids" }
    }
    return nil
}

function (mutable s: &ConnIDState).handle_retire_conn_id(mutable c: &Conn, seq: int64) -> Error {
    if seq >= s.next_local_seq {
        return LocalTransportError { code: ERR_PROTOCOL_VIOLATION, reason: "RETIRE_CONNECTION_ID for unissued sequence number" }
    }
    for i in 0..<s.local.length() {
        if s.local[i].seq == seq {
            let cid = s.local[i].cid
            c.endpoint.conns_map.update_conn_i_ds(function(mutable conns: &ConnsMap) {
                conns.retire_conn_id(c, cid)
            })
            s.local = s.local[..<i].extend(s.local[i + 1..])
            break
        }
    }
    s.issue_local_i_ds(c)
    return nil
}

function (mutable s: &ConnIDState).ack_or_loss_new_connection_id(pnum: PacketNumber, seq: int64, fate: PacketFate) {
    for i in 0..<s.local.length() {
        if s.local[i].seq != seq {
            continue
        }
        s.local[i].send.ack_or_loss(pnum, fate)
        if fate != PACKET_ACKED {
            s.need_send = true
        }
        return
    }
}

function (mutable s: &ConnIDState).ack_or_loss_retire_connection_id(pnum: PacketNumber, seq: int64, fate: PacketFate) {
    s.remote_retiring_sent.sub(seq, seq + 1)
    if fate == PACKET_LOST {
        s.remote_retiring.add(seq, seq + 1)
        s.need_send = true
    }
}

// ConnIDState.append_frames appends NEW_CONNECTION_ID and RETIRE_CONNECTION_ID frames
// to the current packet.
// It returns true if no more frames need appending,
// false if not everything fit in the current packet.
function (mutable s: &ConnIDState).append_frames(mutable c: &Conn, pnum: PacketNumber, pto: boolean) -> boolean {
    if not s.need_send and not pto {
        return true
    }
    let mutable retire_before = 0 as int64
    if s.local[0].seq != -1 {
        retire_before = s.local[0].seq
    }
    for i in 0..<s.local.length() {
        if not s.local[i].send.should_send_pto(pto) {
            continue
        }
        if not c.w.append_new_connection_id_frame(s.local[i].seq, retire_before, s.local[i].cid, c.endpoint.reset_gen.token_for_conn_id(s.local[i].cid)) {
            return false
        }
        s.local[i].send.set_sent(pnum)
    }
    if pto {
        for r in s.remote_retiring_sent {
            {
                let mutable cid = r.start
                while cid < r.end {
                    if not c.w.append_retire_connection_id_frame(cid) {
                        return false
                    }
                    cid += 1
                }
            }
        }
    }
    while s.remote_retiring.num_ranges() > 0 {
        let cid = s.remote_retiring.min()
        if not c.w.append_retire_connection_id_frame(cid) {
            return false
        }
        s.remote_retiring.sub(cid, cid + 1)
        s.remote_retiring_sent.add(cid, cid + 1)
    }
    s.need_send = false
    return true
}

function clone_bytes(b: [byte]) -> [byte] {
    let n = ([byte])::with_length(b.length())
    n.copy_from(b)
    return n
}

function (c: &Conn).new_conn_id(seq: int64) -> ([byte], Error) {
    if c.test_hooks != nil {
        return c.test_hooks.new_conn_id(seq)
    }
    return new_random_conn_id(seq)
}

function new_random_conn_id(_: int64) -> ([byte], Error) {
    let id = ([byte])::with_length(CONN_ID_LEN)
    {
        let (_, err) = rand::read(id)
        if err != nil {
            return (nil, err)
        }
    }
    return (id, nil)
}
