// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/vendor/golang.org/x/net/quic/conn_recv.go
module quic

import bytes
import encoding.binary
import errors
import time

function (mutable c: &Conn).handle_datagram(now: time::Time, dgram: &Datagram) -> boolean {
    if not c.local_addr_field.is_valid() {
        c.local_addr_field = dgram.local_addr
    }
    if dgram.peer_addr.is_valid() and dgram.peer_addr != c.peer_addr {
        if c.side == CLIENT_SIDE {
            return false
        }
        return false
    }
    let mutable buf = dgram.b
    c.loss.datagram_received(now, buf.length())
    if c.is_draining() {
        return false
    }
    while buf.length() > 0 {
        let mutable n: integer = 0
        let ptype = get_packet_type(buf)
        when ptype is {
            PACKET_TYPE_INITIAL => {
                if c.side == SERVER_SIDE and dgram.b.length() < PADDED_INITIAL_DATAGRAM_SIZE {
                    return false
                }
                n = c.handle_long_header(now, dgram, ptype, INITIAL_SPACE, c.keys_initial.r, buf)
            }
            PACKET_TYPE_HANDSHAKE => {
                n = c.handle_long_header(now, dgram, ptype, HANDSHAKE_SPACE, c.keys_handshake.r, buf)
            }
            PACKET_TYPE1_RTT => {
                n = c.handle1_rtt(now, dgram, buf)
            }
            PACKET_TYPE_RETRY => {
                c.handle_retry(now, buf)
                return true
            }
            PACKET_TYPE_VERSION_NEGOTIATION => {
                c.handle_version_negotiation(now, buf)
                return true
            }
            _ => {
                n = -1
            }
        }
        if n <= 0 {
            if buf.length() == dgram.b.length() and buf.length() > STATELESS_RESET_TOKEN_LEN {
                let token: StatelessResetToken = StatelessResetToken::zero()
                token[..].copy_from(buf[buf.length() - token.length()..])
                if c.handle_stateless_reset(now, token) {
                    return true
                }
            }
            return false
        }
        c.idle_handle_packet_received(now)
        buf = buf[n..]
    }
    return true
}

function (mutable c: &Conn).handle_long_header(now: time::Time, dgram: &Datagram, ptype: PacketType, space: NumberSpace, k: FixedKeys, buf: [byte]) -> integer {
    if not k.is_set() {
        return skip_long_header_packet(buf)
    }
    let pnum_max = c.acks[space].largest_seen()
    let (p, n) = parse_long_header_packet(buf, k, pnum_max)
    if n < 0 {
        return -1
    }
    if buf[0] & RESERVED_LONG_BITS != 0 {
        c.abort_inner(now, LocalTransportError { code: ERR_PROTOCOL_VIOLATION, reason: "reserved header bits are not zero" })
        return -1
    }
    if p.version != QUIC_VERSION1 {
        c.abort_inner(now, LocalTransportError { code: ERR_PROTOCOL_VIOLATION, reason: "protocol version changed during handshake" })
        return -1
    }
    if not c.acks[space].should_process(p.num) {
        return n
    }
    if log_packets {
        log_inbound_long_packet(c, p)
    }
    if c.log_enabled(Q_LOG_LEVEL_PACKET) {
        c.log_long_packet_received(p, buf[..<n])
    }
    c.conn_id_state.handle_packet(c, p.ptype, p.src_conn_id)
    let ack_eliciting = c.handle_frames(now, dgram, ptype, space, p.payload)
    c.acks[space].receive(now, space, p.num, ack_eliciting, dgram.ecn)
    if p.ptype == PACKET_TYPE_HANDSHAKE and c.side == SERVER_SIDE {
        c.loss.validate_client_address()
        c.discard_keys(now, INITIAL_SPACE)
    }
    return n
}

function (mutable c: &Conn).handle1_rtt(now: time::Time, dgram: &Datagram, buf: [byte]) -> integer {
    if not c.keys_app_data.can_read() {
        return buf.length()
    }
    let pnum_max = c.acks[APP_DATA_SPACE].largest_seen()
    let (p, err) = parse1_rtt_packet(buf, &c.keys_app_data, CONN_ID_LEN, pnum_max)
    if err != nil {
        {
            let (_, ok) = try_as<LocalTransportError>(err)
            if ok {
                c.abort_inner(now, err)
            }
        }
        return -1
    }
    if buf[0] & RESERVED1_RTT_BITS != 0 {
        c.abort_inner(now, LocalTransportError { code: ERR_PROTOCOL_VIOLATION, reason: "reserved header bits are not zero" })
        return -1
    }
    if not c.acks[APP_DATA_SPACE].should_process(p.num) {
        return buf.length()
    }
    if log_packets {
        log_inbound_short_packet(c, p)
    }
    if c.log_enabled(Q_LOG_LEVEL_PACKET) {
        c.log1_rtt_packet_received(p, buf)
    }
    let ack_eliciting = c.handle_frames(now, dgram, PACKET_TYPE1_RTT, APP_DATA_SPACE, p.payload)
    c.acks[APP_DATA_SPACE].receive(now, APP_DATA_SPACE, p.num, ack_eliciting, dgram.ecn)
    return buf.length()
}

function (mutable c: &Conn).handle_retry(now: time::Time, pkt: [byte]) {
    if c.side != CLIENT_SIDE {
        return
    }
    if not c.keys_initial.can_read() {
        return
    }
    if c.acks[INITIAL_SPACE].seen.num_ranges() != 0 {
        return
    }
    if c.retry_token != nil {
        return
    }
    let (p, ok) = parse_retry_packet(pkt, c.conn_id_state.original_dst_conn_id)
    if not ok {
        return
    }
    if p.token.length() == 0 {
        return
    }
    c.retry_token = clone_bytes(p.token)
    c.conn_id_state.handle_retry_packet(p.src_conn_id)
    c.keys_initial = initial_keys(p.src_conn_id, c.side)
    c.loss.discard_packets(INITIAL_SPACE, c.log, c.handle_ack_or_loss)
    if c.test_hooks != nil {
        c.test_hooks.init(false)
    }
}

let err_version_negotiation = errors::new("server does not support QUIC version 1")

function (mutable c: &Conn).handle_version_negotiation(now: time::Time, pkt: [byte]) {
    if c.side != CLIENT_SIDE {
        return
    }
    if not c.keys_initial.can_read() {
        return
    }
    if c.acks[INITIAL_SPACE].seen.num_ranges() != 0 {
        return
    }
    let (_, src_conn_id, mutable versions) = parse_version_negotiation(pkt)
    if c.conn_id_state.remote.length() < 1 or not bytes::equal(c.conn_id_state.remote[0].conn_id.cid, src_conn_id) {
        return
    }
    while versions.length() >= 4 {
        let ver = binary::big_endian.uint32(versions)
        if ver == 1 {
            return
        }
        versions = versions[4..]
    }
    c.abort_immediately(now, err_version_negotiation)
}

function (mutable c: &Conn).handle_frames(now: time::Time, dgram: &Datagram, ptype: PacketType, space: NumberSpace, mutable payload: [byte]) -> boolean {
    let mutable ack_eliciting: boolean = false
    if payload.length() == 0 {
        c.abort_inner(now, LocalTransportError { code: ERR_PROTOCOL_VIOLATION, reason: "packet contains no frames" })
        return false
    }
    let frame_ok = function(mutable c: &Conn, ptype: PacketType, mask: PacketType) -> boolean {
        if ptype & mask == 0 {
            c.abort_inner(now, LocalTransportError { code: ERR_PROTOCOL_VIOLATION, reason: "frame not allowed in packet" })
            return false
        }
        return true
    }
    const IH_1 = PACKET_TYPE_INITIAL | PACKET_TYPE_HANDSHAKE | PACKET_TYPE1_RTT
    const _01 = PACKET_TYPE0_RTT | PACKET_TYPE1_RTT
    const _1 = PACKET_TYPE1_RTT
    let mutable has_crypto = false
    while payload.length() > 0 {
        when payload[0] is {
            FRAME_TYPE_PADDING | FRAME_TYPE_ACK | FRAME_TYPE_ACK_ECN | FRAME_TYPE_CONNECTION_CLOSE_TRANSPORT | FRAME_TYPE_CONNECTION_CLOSE_APPLICATION => {
            }
            _ => {
                ack_eliciting = true
            }
        }
        let mutable n = -1
        when payload[0] is {
            FRAME_TYPE_PADDING => {
                n = 1
            }
            FRAME_TYPE_PING => {
                n = 1
            }
            FRAME_TYPE_ACK | FRAME_TYPE_ACK_ECN => {
                if not frame_ok(c, ptype, IH_1) {
                    return ack_eliciting
                }
                n = c.handle_ack_frame(now, space, payload)
            }
            FRAME_TYPE_RESET_STREAM => {
                if not frame_ok(c, ptype, _01) {
                    return ack_eliciting
                }
                n = c.handle_reset_stream_frame(now, space, payload)
            }
            FRAME_TYPE_STOP_SENDING => {
                if not frame_ok(c, ptype, _01) {
                    return ack_eliciting
                }
                n = c.handle_stop_sending_frame(now, space, payload)
            }
            FRAME_TYPE_CRYPTO => {
                if not frame_ok(c, ptype, IH_1) {
                    return ack_eliciting
                }
                has_crypto = true
                n = c.handle_crypto_frame(now, space, payload)
            }
            FRAME_TYPE_NEW_TOKEN => {
                if not frame_ok(c, ptype, _1) {
                    return ack_eliciting
                }
                (_, n) = consume_new_token_frame(payload)
            }
            0x08 | 0x09 | 0x0a | 0x0b | 0x0c | 0x0d | 0x0e | 0x0f => {
                if not frame_ok(c, ptype, _01) {
                    return ack_eliciting
                }
                n = c.handle_stream_frame(now, space, payload)
            }
            FRAME_TYPE_MAX_DATA => {
                if not frame_ok(c, ptype, _01) {
                    return ack_eliciting
                }
                n = c.handle_max_data_frame(now, payload)
            }
            FRAME_TYPE_MAX_STREAM_DATA => {
                if not frame_ok(c, ptype, _01) {
                    return ack_eliciting
                }
                n = c.handle_max_stream_data_frame(now, payload)
            }
            FRAME_TYPE_MAX_STREAMS_BIDI | FRAME_TYPE_MAX_STREAMS_UNI => {
                if not frame_ok(c, ptype, _01) {
                    return ack_eliciting
                }
                n = c.handle_max_streams_frame(now, payload)
            }
            FRAME_TYPE_DATA_BLOCKED => {
                if not frame_ok(c, ptype, _01) {
                    return ack_eliciting
                }
                (_, n) = consume_data_blocked_frame(payload)
            }
            FRAME_TYPE_STREAMS_BLOCKED_BIDI | FRAME_TYPE_STREAMS_BLOCKED_UNI => {
                if not frame_ok(c, ptype, _01) {
                    return ack_eliciting
                }
                (_, _, n) = consume_streams_blocked_frame(payload)
            }
            FRAME_TYPE_STREAM_DATA_BLOCKED => {
                if not frame_ok(c, ptype, _01) {
                    return ack_eliciting
                }
                (_, _, n) = consume_stream_data_blocked_frame(payload)
            }
            FRAME_TYPE_NEW_CONNECTION_ID => {
                if not frame_ok(c, ptype, _01) {
                    return ack_eliciting
                }
                n = c.handle_new_connection_id_frame(now, space, payload)
            }
            FRAME_TYPE_RETIRE_CONNECTION_ID => {
                if not frame_ok(c, ptype, _01) {
                    return ack_eliciting
                }
                n = c.handle_retire_connection_id_frame(now, space, payload)
            }
            FRAME_TYPE_PATH_CHALLENGE => {
                if not frame_ok(c, ptype, _01) {
                    return ack_eliciting
                }
                n = c.handle_path_challenge_frame(now, dgram, space, payload)
            }
            FRAME_TYPE_PATH_RESPONSE => {
                if not frame_ok(c, ptype, _1) {
                    return ack_eliciting
                }
                n = c.handle_path_response_frame(now, space, payload)
            }
            FRAME_TYPE_CONNECTION_CLOSE_TRANSPORT => {
                n = c.handle_connection_close_transport_frame(now, payload)
            }
            FRAME_TYPE_CONNECTION_CLOSE_APPLICATION => {
                if not frame_ok(c, ptype, _01) {
                    return ack_eliciting
                }
                n = c.handle_connection_close_application_frame(now, payload)
            }
            FRAME_TYPE_HANDSHAKE_DONE => {
                if not frame_ok(c, ptype, _1) {
                    return ack_eliciting
                }
                n = c.handle_handshake_done_frame(now, space, payload)
            }
        }
        if n < 0 {
            c.abort_inner(now, LocalTransportError { code: ERR_FRAME_ENCODING, reason: "frame encoding error" })
            return false
        }
        payload = payload[n..]
    }
    if has_crypto {
        {
            let err = c.handle_tls_events(now)
            if err != nil {
                c.abort_inner(now, err)
            }
        }
    }
    return ack_eliciting
}

function (mutable c: &Conn).handle_ack_frame(now: time::Time, space: NumberSpace, payload: [byte]) -> integer {
    c.loss.receive_ack_start()
    let (largest, ack_delay, ecn, n) = consume_ack_frame(payload, function(range_index: integer, start: PacketNumber, end: PacketNumber) {
        {
            let err = c.loss.receive_ack_range(now, space, range_index, start, end, c.handle_ack_or_loss)
            if err != nil {
                c.abort_inner(now, err)
                return
            }
        }
    })
    _ = ecn
    let mutable delay: time::Duration = 0
    if c.peer_ack_delay_exponent >= 0 {
        delay = ack_delay.duration(c.peer_ack_delay_exponent as uint8)
    }
    c.loss.receive_ack_end(now, c.log, space, delay, c.handle_ack_or_loss)
    if space == APP_DATA_SPACE {
        c.keys_app_data.handle_ack_for(largest)
    }
    return n
}

function (mutable c: &Conn).handle_max_data_frame(now: time::Time, payload: [byte]) -> integer {
    let (max_data, n) = consume_max_data_frame(payload)
    if n < 0 {
        return -1
    }
    c.streams.outflow.set_max_data(max_data)
    return n
}

function (mutable c: &Conn).handle_max_stream_data_frame(now: time::Time, payload: [byte]) -> integer {
    let (id, max_stream_data, n) = consume_max_stream_data_frame(payload)
    if n < 0 {
        return -1
    }
    {
        let mutable s = c.stream_for_frame(now, id, SEND_STREAM)
        if s != nil {
            {
                let err = s.handle_max_stream_data(max_stream_data)
                if err != nil {
                    c.abort_inner(now, err)
                    return -1
                }
            }
        }
    }
    return n
}

function (mutable c: &Conn).handle_max_streams_frame(now: time::Time, payload: [byte]) -> integer {
    let (styp, max, n) = consume_max_streams_frame(payload)
    if n < 0 {
        return -1
    }
    c.streams.local_limit[styp].set_max(max)
    return n
}

function (mutable c: &Conn).handle_reset_stream_frame(now: time::Time, space: NumberSpace, payload: [byte]) -> integer {
    let (id, code, final_size, n) = consume_reset_stream_frame(payload)
    if n < 0 {
        return -1
    }
    {
        let mutable s = c.stream_for_frame(now, id, RECV_STREAM)
        if s != nil {
            {
                let err = s.handle_reset(code, final_size)
                if err != nil {
                    c.abort_inner(now, err)
                }
            }
        }
    }
    return n
}

function (mutable c: &Conn).handle_stop_sending_frame(now: time::Time, space: NumberSpace, payload: [byte]) -> integer {
    let (id, code, n) = consume_stop_sending_frame(payload)
    if n < 0 {
        return -1
    }
    {
        let mutable s = c.stream_for_frame(now, id, SEND_STREAM)
        if s != nil {
            {
                let err = s.handle_stop_sending(code)
                if err != nil {
                    c.abort_inner(now, err)
                }
            }
        }
    }
    return n
}

function (mutable c: &Conn).handle_crypto_frame(now: time::Time, space: NumberSpace, payload: [byte]) -> integer {
    let (off, data, n) = consume_crypto_frame(payload)
    let err = c.handle_crypto(now, space, off, data)
    if err != nil {
        c.abort_inner(now, err)
        return -1
    }
    return n
}

function (mutable c: &Conn).handle_stream_frame(now: time::Time, space: NumberSpace, payload: [byte]) -> integer {
    let (id, off, fin, b, n) = consume_stream_frame(payload)
    if n < 0 {
        return -1
    }
    {
        let mutable s = c.stream_for_frame(now, id, RECV_STREAM)
        if s != nil {
            {
                let err = s.handle_data(off, b, fin)
                if err != nil {
                    c.abort_inner(now, err)
                }
            }
        }
    }
    return n
}

function (mutable c: &Conn).handle_new_connection_id_frame(now: time::Time, space: NumberSpace, payload: [byte]) -> integer {
    let (seq, retire, conn_id, reset_token, n) = consume_new_connection_id_frame(payload)
    if n < 0 {
        return -1
    }
    {
        let err = c.conn_id_state.handle_new_conn_id(c, seq, retire, conn_id, reset_token)
        if err != nil {
            c.abort_inner(now, err)
        }
    }
    return n
}

function (mutable c: &Conn).handle_retire_connection_id_frame(now: time::Time, space: NumberSpace, payload: [byte]) -> integer {
    let (seq, n) = consume_retire_connection_id_frame(payload)
    if n < 0 {
        return -1
    }
    {
        let err = c.conn_id_state.handle_retire_conn_id(c, seq)
        if err != nil {
            c.abort_inner(now, err)
        }
    }
    return n
}

function (mutable c: &Conn).handle_path_challenge_frame(now: time::Time, dgram: &Datagram, space: NumberSpace, payload: [byte]) -> integer {
    let (data, n) = consume_path_challenge_frame(payload)
    if n < 0 {
        return -1
    }
    c.handle_path_challenge(now, dgram, data)
    return n
}

function (mutable c: &Conn).handle_path_response_frame(now: time::Time, space: NumberSpace, payload: [byte]) -> integer {
    let (data, n) = consume_path_response_frame(payload)
    if n < 0 {
        return -1
    }
    c.handle_path_response(now, data)
    return n
}

function (mutable c: &Conn).handle_connection_close_transport_frame(now: time::Time, payload: [byte]) -> integer {
    let (code, _, reason, n) = consume_connection_close_transport_frame(payload)
    if n < 0 {
        return -1
    }
    c.handle_peer_connection_close(now, PeerTransportError { code: code, reason: reason })
    return n
}

function (mutable c: &Conn).handle_connection_close_application_frame(now: time::Time, payload: [byte]) -> integer {
    let (code, reason, n) = consume_connection_close_application_frame(payload)
    if n < 0 {
        return -1
    }
    c.handle_peer_connection_close(now, &ApplicationError { code: code, reason: reason })
    return n
}

function (mutable c: &Conn).handle_handshake_done_frame(now: time::Time, space: NumberSpace, payload: [byte]) -> integer {
    if c.side == SERVER_SIDE {
        c.abort_inner(now, LocalTransportError { code: ERR_PROTOCOL_VIOLATION, reason: "client sent HANDSHAKE_DONE" })
        return -1
    }
    if c.is_alive() {
        c.confirm_handshake(now)
    }
    return 1
}

let err_stateless_reset = errors::new("received stateless reset")

function (mutable c: &Conn).handle_stateless_reset(now: time::Time, reset_token: StatelessResetToken) -> boolean {
    if not c.conn_id_state.is_valid_stateless_reset_token(reset_token) {
        return false
    }
    c.set_final_error(err_stateless_reset)
    c.enter_draining(now)
    return true
}
