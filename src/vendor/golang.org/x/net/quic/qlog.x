// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/vendor/golang.org/x/net/quic/qlog.go
module quic

import context
import encoding.hex
import log.slog
import net.netip
import time

// Q_LOG_LEVEL_FRAME includes per-frame information.
// When this level is enabled, packet_sent and packet_received events will
// contain information on individual frames sent/received.
export const Q_LOG_LEVEL_FRAME = (-6) as slog::Level

// Q_LOG_LEVEL_PACKET events occur at most once per packet sent or received.
// For example: packet_sent, packet_received.
export const Q_LOG_LEVEL_PACKET = (-4) as slog::Level

// Q_LOG_LEVEL_CONN events occur multiple times over a connection's lifetime,
// but less often than the frequency of individual packets.
// For example: connection_state_updated.
export const Q_LOG_LEVEL_CONN = (-2) as slog::Level

// Q_LOG_LEVEL_ENDPOINT events occur at most once per connection.
// For example: connection_started, connection_closed.
export const Q_LOG_LEVEL_ENDPOINT = 0 as slog::Level

function (c: &Conn).log_enabled(level: slog::Level) -> boolean {
    return log_enabled(c.log, level)
}

function log_enabled(mutable log: &slog::Logger, level: slog::Level) -> boolean {
    return log != nil and log.enabled(context::background(), level)
}

// slog_hexstring returns a slog.Attr for a value of the hexstring type.
// https://www.ietf.org/archive/id/draft-ietf-quic-qlog-main-schema-04.html#section-1.1.1
function slog_hexstring(key: string, value: [byte]) -> slog::Attr {
    return slog::string_val(key, hex::encode_to_string(value))
}

function slog_addr(key: string, value: netip::Addr) -> slog::Attr {
    return slog::string_val(key, value.string())
}

function (mutable c: &Conn).log_connection_started(mutable original_dst_conn_id: [byte], peer_addr: netip::AddrPort) {
    if c.config.q_log_logger == nil or not c.config.q_log_logger.enabled(context::background(), Q_LOG_LEVEL_ENDPOINT) {
        return
    }
    let mutable vantage: string = ""
    if c.side == CLIENT_SIDE {
        vantage = "client"
        original_dst_conn_id = c.conn_id_state.original_dst_conn_id
    } else {
        vantage = "server"
    }
    c.log = c.config.q_log_logger.with(slog_hexstring("group_id", original_dst_conn_id), slog::group("vantage_point", slog::string_val("name", "go quic"), slog::string_val("type", vantage)))
    let local_addr = c.endpoint.local_addr()
    c.log.log_attrs(context::background(), Q_LOG_LEVEL_ENDPOINT, "connectivity:connection_started", slog_addr("src_ip", local_addr.addr()), slog::int_val("src_port", local_addr.port() as integer), slog_hexstring("src_cid", c.conn_id_state.local[0].cid), slog_addr("dst_ip", peer_addr.addr()), slog::int_val("dst_port", peer_addr.port() as integer), slog_hexstring("dst_cid", c.conn_id_state.remote[0].conn_id.cid))
}

function (mutable c: &Conn).log_connection_closed() {
    if not c.log_enabled(Q_LOG_LEVEL_ENDPOINT) {
        return
    }
    let err = c.lifetime.final_err
    let mutable trigger = "error"
    when err is {
        &ApplicationError => {
            trigger = "application"
        }
        LocalTransportError as e => {
            when err is {
                err_handshake_timeout => {
                    trigger = "handshake_timeout"
                }
                _ => {
                    if e.code == ERR_NO {
                        trigger = "clean"
                    }
                }
            }
        }
        PeerTransportError as e => {
            if e.code == ERR_NO {
                trigger = "clean"
            }
        }
        _ => {
            when err is {
                err_idle_timeout => {
                    trigger = "idle_timeout"
                }
                err_stateless_reset => {
                    trigger = "stateless_reset"
                }
            }
        }
    }
    c.log.log_attrs(context::background(), Q_LOG_LEVEL_ENDPOINT, "connectivity:connection_closed", slog::string_val("trigger", trigger))
}

function (mutable c: &Conn).log_packet_dropped(dgram: &Datagram) {
    c.log.log_attrs(context::background(), Q_LOG_LEVEL_PACKET, "connectivity:packet_dropped")
}

function (mutable c: &Conn).log_long_packet_received(p: LongPacket, pkt: [byte]) {
    let mutable frames = slog::Attr {}
    if c.log_enabled(Q_LOG_LEVEL_FRAME) {
        frames = c.packet_frames_attr(p.payload)
    }
    c.log.log_attrs(context::background(), Q_LOG_LEVEL_PACKET, "transport:packet_received", slog::group("header", slog::string_val("packet_type", p.ptype.qlog_string()), slog::uint64_val("packet_number", p.num as uint64), slog::uint64_val("flags", pkt[0] as uint64), slog_hexstring("scid", p.src_conn_id), slog_hexstring("dcid", p.dst_conn_id)), slog::group("raw", slog::int_val("length", pkt.length())), frames)
}

function (mutable c: &Conn).log1_rtt_packet_received(p: ShortPacket, pkt: [byte]) {
    let mutable frames = slog::Attr {}
    if c.log_enabled(Q_LOG_LEVEL_FRAME) {
        frames = c.packet_frames_attr(p.payload)
    }
    let (dst_conn_id, _) = dst_conn_id_for_datagram(pkt)
    c.log.log_attrs(context::background(), Q_LOG_LEVEL_PACKET, "transport:packet_received", slog::group("header", slog::string_val("packet_type", PACKET_TYPE1_RTT.qlog_string()), slog::uint64_val("packet_number", p.num as uint64), slog::uint64_val("flags", pkt[0] as uint64), slog_hexstring("dcid", dst_conn_id)), slog::group("raw", slog::int_val("length", pkt.length())), frames)
}

function (mutable c: &Conn).log_packet_sent(ptype: PacketType, pnum: PacketNumber, src: [byte], dst: [byte], pkt_len: integer, payload: [byte]) {
    let mutable frames = slog::Attr {}
    if c.log_enabled(Q_LOG_LEVEL_FRAME) {
        frames = c.packet_frames_attr(payload)
    }
    let mutable scid = slog::Attr {}
    if src.length() > 0 {
        scid = slog_hexstring("scid", src)
    }
    c.log.log_attrs(context::background(), Q_LOG_LEVEL_PACKET, "transport:packet_sent", slog::group("header", slog::string_val("packet_type", ptype.qlog_string()), slog::uint64_val("packet_number", pnum as uint64), scid, slog_hexstring("dcid", dst)), slog::group("raw", slog::int_val("length", pkt_len)), frames)
}

// Conn.packet_frames_attr returns the "frames" attribute containing the frames in a packet.
// We currently pass this as a slog Any containing a []slog.Value,
// where each Value is a debugFrame that implements slog.LogValuer.
// This isn't tremendously efficient, but avoids the need to put a JSON encoder
// in the quic package or a frame parser in the qlog package.
function (c: &Conn).packet_frames_attr(mutable payload: [byte]) -> slog::Attr {
    let mutable frames: [slog::Value] = nil
    while payload.length() > 0 {
        let (f, n) = parse_debug_frame(payload)
        if n < 0 {
            break
        }
        payload = payload[n..]
        {
            let f = f
            when f is {
                DebugFrameAck as f => {
                    let mutable ack_delay = (-1) as time::Duration
                    if c.peer_ack_delay_exponent >= 0 {
                        ack_delay = f.ack_delay.duration(c.peer_ack_delay_exponent as uint8)
                    }
                    frames = frames.appending(slog::any_value(DebugFrameScaledAck { ranges: f.ranges, ack_delay: ack_delay }))
                }
                _ => {
                    frames = frames.appending(slog::any_value(f))
                }
            }
        }
    }
    return slog::any_val("frames", frames)
}

function (mutable c: &Conn).log_packet_lost(space: NumberSpace, sent: &SentPacket) {
    c.log.log_attrs(context::background(), Q_LOG_LEVEL_PACKET, "recovery:packet_lost", slog::group("header", slog::string_val("packet_type", sent.ptype.qlog_string()), slog::uint64_val("packet_number", sent.num as uint64)))
}
