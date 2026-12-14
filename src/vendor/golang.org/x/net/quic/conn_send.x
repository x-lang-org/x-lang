// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/vendor/golang.org/x/net/quic/conn_send.go
module quic

import crypto.tls
import errors
import time

// Conn.maybe_send sends datagrams, if possible.
// If sending is blocked by pacing, it returns the next time
// a datagram may be sent.
// If sending is blocked indefinitely, it returns the zero Time.
function (mutable c: &Conn).maybe_send(now: time::Time) -> time::Time {
    let mutable underutilized = false
    defer function() {
        c.loss.cc.set_underutilized(c.log, underutilized)
    }()
    loop {
        let (limit, next) = c.loss.send_limit(now)
        if limit == CC_BLOCKED {
            return next
        }
        if not c.send_ok(now) {
            return time::Time {}
        }
        c.w.reset(c.loss.max_send_size())
        let (dst_conn_id, ok) = c.conn_id_state.dst_conn_id()
        if not ok {
            return time::Time {}
        }
        let mutable pad = false
        let mutable sent_initial: &SentPacket = nil
        if c.keys_initial.can_write() {
            let pnum_max_acked = c.loss.spaces[INITIAL_SPACE].max_acked
            let pnum = c.loss.next_number(INITIAL_SPACE)
            let p = LongPacket {
                ptype: PACKET_TYPE_INITIAL,
                version: QUIC_VERSION1,
                num: pnum,
                dst_conn_id: dst_conn_id,
                src_conn_id: c.conn_id_state.src_conn_id(),
                extra: c.retry_token,
            }
            c.w.start_protected_long_header_packet(pnum_max_acked, p)
            c.append_frames(now, INITIAL_SPACE, pnum, limit)
            if log_packets {
                log_sent_packet(c, PACKET_TYPE_INITIAL, pnum, p.src_conn_id, p.dst_conn_id, c.w.payload())
            }
            if c.log_enabled(Q_LOG_LEVEL_PACKET) and c.w.payload().length() > 0 {
                c.log_packet_sent(PACKET_TYPE_INITIAL, pnum, p.src_conn_id, p.dst_conn_id, c.w.packet_len(), c.w.payload())
            }
            sent_initial = c.w.finish_protected_long_header_packet(pnum_max_acked, c.keys_initial.w, p)
            if sent_initial != nil {
                if c.side == CLIENT_SIDE or sent_initial.ack_eliciting {
                    pad = true
                }
            }
        }
        if c.keys_handshake.can_write() {
            let pnum_max_acked = c.loss.spaces[HANDSHAKE_SPACE].max_acked
            let pnum = c.loss.next_number(HANDSHAKE_SPACE)
            let p = LongPacket {
                ptype: PACKET_TYPE_HANDSHAKE,
                version: QUIC_VERSION1,
                num: pnum,
                dst_conn_id: dst_conn_id,
                src_conn_id: c.conn_id_state.src_conn_id(),
            }
            c.w.start_protected_long_header_packet(pnum_max_acked, p)
            c.append_frames(now, HANDSHAKE_SPACE, pnum, limit)
            if log_packets {
                log_sent_packet(c, PACKET_TYPE_HANDSHAKE, pnum, p.src_conn_id, p.dst_conn_id, c.w.payload())
            }
            if c.log_enabled(Q_LOG_LEVEL_PACKET) and c.w.payload().length() > 0 {
                c.log_packet_sent(PACKET_TYPE_HANDSHAKE, pnum, p.src_conn_id, p.dst_conn_id, c.w.packet_len(), c.w.payload())
            }
            {
                let sent = c.w.finish_protected_long_header_packet(pnum_max_acked, c.keys_handshake.w, p)
                if sent != nil {
                    c.packet_sent(now, HANDSHAKE_SPACE, sent)
                    if c.side == CLIENT_SIDE {
                        c.discard_keys(now, INITIAL_SPACE)
                    }
                }
            }
        }
        if c.keys_app_data.can_write() {
            let pnum_max_acked = c.loss.spaces[APP_DATA_SPACE].max_acked
            let pnum = c.loss.next_number(APP_DATA_SPACE)
            c.w.start1_rtt_packet(pnum, pnum_max_acked, dst_conn_id)
            c.append_frames(now, APP_DATA_SPACE, pnum, limit)
            if pad and c.w.payload().length() > 0 {
                c.w.append_padding_to(PADDED_INITIAL_DATAGRAM_SIZE)
                pad = false
            }
            if log_packets {
                log_sent_packet(c, PACKET_TYPE1_RTT, pnum, nil, dst_conn_id, c.w.payload())
            }
            if c.log_enabled(Q_LOG_LEVEL_PACKET) and c.w.payload().length() > 0 {
                c.log_packet_sent(PACKET_TYPE1_RTT, pnum, nil, dst_conn_id, c.w.packet_len(), c.w.payload())
            }
            {
                let sent = c.w.finish1_rtt_packet(pnum, pnum_max_acked, dst_conn_id, &c.keys_app_data)
                if sent != nil {
                    c.packet_sent(now, APP_DATA_SPACE, sent)
                    if c.skip.should_skip(pnum + 1) {
                        c.loss.skip_number(now, APP_DATA_SPACE)
                        c.skip.update_number_skip(c)
                    }
                }
            }
        }
        let mutable buf = c.w.datagram()
        if buf.length() == 0 {
            if limit == CC_OK {
                underutilized = true
            }
            return next
        }
        if sent_initial != nil {
            if pad {
                while buf.length() < PADDED_INITIAL_DATAGRAM_SIZE {
                    buf = buf.appending(0)
                    sent_initial.size += 1
                    sent_initial.in_flight = true
                }
            }
            if c.keys_initial.can_write() {
                c.packet_sent(now, INITIAL_SPACE, sent_initial)
            }
        }
        c.endpoint.send_datagram(Datagram { b: buf, peer_addr: c.peer_addr })
    }
}

function (mutable c: &Conn).packet_sent(now: time::Time, space: NumberSpace, sent: &SentPacket) {
    c.idle_handle_packet_sent(now, sent)
    c.loss.packet_sent(now, c.log, space, sent)
}

function (mutable c: &Conn).append_frames(now: time::Time, space: NumberSpace, pnum: PacketNumber, limit: CcLimit) {
    if c.lifetime.local_err != nil {
        c.append_connection_close_frame(now, space, c.lifetime.local_err)
        return
    }
    let should_send_ack = c.acks[space].should_send_ack(now)
    if limit != CC_OK {
        if should_send_ack and c.append_ack_frame(now, space) {
            c.acks[space].sent_ack()
        }
        return
    }
    if c.append_ack_frame(now, space) {
        defer function() {
            if not should_send_ack and not c.w.sent.ack_eliciting {
                c.w.abandon_packet()
                return
            }
            c.acks[space].sent_ack()
            if not c.w.sent.ack_eliciting and c.should_make_packet_ack_eliciting() {
                c.w.append_ping_frame()
            }
        }()
    }
    if limit != CC_OK {
        return
    }
    let pto = c.loss.pto_expired
    c.crypto[space].data_to_send(pto, function(off: int64, size: int64) -> int64 {
        let (b, _) = c.w.append_crypto_frame(off, size as integer)
        c.crypto[space].send_data(off, b)
        return b.length() as int64
    })
    if space == c.test_send_ping_space and c.test_send_ping.should_send_pto(pto) {
        if not c.w.append_ping_frame() {
            return
        }
        c.test_send_ping.set_sent(pnum)
    }
    if space == APP_DATA_SPACE {
        if c.handshake_confirmed.should_send_pto(pto) {
            if not c.w.append_handshake_done_frame() {
                return
            }
            c.handshake_confirmed.set_sent(pnum)
        }
        if not c.conn_id_state.append_frames(c, pnum, pto) {
            return
        }
        {
            let (pad, ok) = c.append_path_frames()
            if not ok {
                return
            } else if pad {
                defer c.w.append_padding_to(SMALLEST_MAX_DATAGRAM_SIZE)
            }
        }
        if not c.append_stream_frames(&c.w, pnum, pto) {
            return
        }
        if not c.append_keep_alive(now) {
            return
        }
    }
    if pto and not c.w.sent.ack_eliciting {
        c.w.append_ping_frame()
    }
}

// Conn.should_make_packet_ack_eliciting is called when sending a packet containing nothing but an ACK frame.
// It reports whether we should add a PING frame to the packet to make it ack-eliciting.
function (mutable c: &Conn).should_make_packet_ack_eliciting() -> boolean {
    if c.keys_app_data.need_ack_eliciting() {
        return true
    }
    if c.loss.consecutive_non_ack_eliciting_packets >= 19 {
        return true
    }
    return false
}

function (mutable c: &Conn).append_ack_frame(now: time::Time, space: NumberSpace) -> boolean {
    let (seen, delay) = c.acks[space].acks_to_send(now)
    if seen.length() == 0 {
        return false
    }
    let d = unscaled_ack_delay_from_duration(delay, ACK_DELAY_EXPONENT)
    return c.w.append_ack_frame(seen, d, c.acks[space].ecn)
}

function (mutable c: &Conn).append_connection_close_frame(now: time::Time, space: NumberSpace, err: Error) {
    c.sent_connection_close(now)
    when err is {
        LocalTransportError as e => {
            c.w.append_connection_close_transport_frame(e.code, 0, e.reason)
        }
        &ApplicationError as e => {
            if space != APP_DATA_SPACE {
                c.w.append_connection_close_transport_frame(ERR_APPLICATION_ERROR, 0, "")
            } else {
                c.w.append_connection_close_application_frame(e.code, e.reason)
            }
        }
        _ => {
            let mutable alert: tls::AlertError = 0
            when {
                errors::as(err, &alert) => {
                    let code = ERR_TLS_BASE + (alert as TransportError)
                    c.w.append_connection_close_transport_frame(code, 0, "")
                }
                _ => {
                    c.w.append_connection_close_transport_frame(ERR_INTERNAL, 0, "")
                }
            }
        }
    }
}
