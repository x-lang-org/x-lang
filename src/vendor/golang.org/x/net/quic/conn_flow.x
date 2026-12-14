// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/vendor/golang.org/x/net/quic/conn_flow.go
module quic

import sync.atomic
import time

// ConnInflow tracks connection-level flow control for data sent by the peer to us.
// There are four byte offsets of significance in the stream of data received from the peer,
// each >= to the previous:
// - bytes read by the user
// - bytes received from the peer
// - limit sent to the peer in a MAX_DATA frame
// - potential new limit to sent to the peer
// We maintain a flow control window, so as bytes are read by the user
// the potential limit is extended correspondingly.
// We keep an atomic counter of bytes read by the user and not yet applied to the
// potential limit (credit). When this count grows large enough, we update the
// new limit to send and mark that we need to send a new MAX_DATA frame.
struct ConnInflow {
    sent: SentVal,
    used_limit: int64,
    sent_limit: int64,
    new_limit: int64,
    credit: atomic::Int64,
}

function (mutable c: &Conn).inflow_init() {
    c.streams.inflow.sent_limit = c.config.max_conn_read_buffer_size_inner()
    c.streams.inflow.new_limit = c.streams.inflow.sent_limit
}

// Conn.handle_stream_bytes_read_off_loop records that the user has consumed bytes from a stream.
// We may extend the peer's flow control window.
// This is called indirectly by the user, via Read or CloseRead.
function (mutable c: &Conn).handle_stream_bytes_read_off_loop(n: int64) {
    if n == 0 {
        return
    }
    if c.should_update_flow_control(c.streams.inflow.credit.add(n)) {
        c.send_msg(function(now: time::Time, mutable c: &Conn) {
            if c.should_update_flow_control(c.streams.inflow.credit.load()) {
                c.send_max_data_update()
            }
        })
    }
}

// Conn.handle_stream_bytes_read_on_loop extends the peer's flow control window after
// data has been discarded due to a RESET_STREAM frame.
// This is called on the conn's loop.
function (mutable c: &Conn).handle_stream_bytes_read_on_loop(n: int64) {
    if c.should_update_flow_control(c.streams.inflow.credit.add(n)) {
        c.send_max_data_update()
    }
}

function (mutable c: &Conn).send_max_data_update() {
    c.streams.inflow.sent.set_unsent()
    c.streams.inflow.new_limit += c.streams.inflow.credit.swap(0)
}

function (mutable c: &Conn).should_update_flow_control(credit: int64) -> boolean {
    return should_update_flow_control(c.config.max_conn_read_buffer_size_inner(), credit)
}

// Conn.handle_stream_bytes_received records that the peer has sent us stream data.
function (mutable c: &Conn).handle_stream_bytes_received(n: int64) -> Error {
    c.streams.inflow.used_limit += n
    if c.streams.inflow.used_limit > c.streams.inflow.sent_limit {
        return LocalTransportError { code: ERR_FLOW_CONTROL, reason: "stream exceeded flow control limit" }
    }
    return nil
}

// Conn.append_max_data_frame appends a MAX_DATA frame to the current packet.
// It returns true if no more frames need appending,
// false if it could not fit a frame in the current packet.
function (mutable c: &Conn).append_max_data_frame(mutable w: &PacketWriter, pnum: PacketNumber, pto: boolean) -> boolean {
    if c.streams.inflow.sent.should_send_pto(pto) {
        c.streams.inflow.new_limit += c.streams.inflow.credit.swap(0)
        if not w.append_max_data_frame(c.streams.inflow.new_limit) {
            return false
        }
        c.streams.inflow.sent_limit = c.streams.inflow.new_limit
        c.streams.inflow.sent.set_sent(pnum)
    }
    return true
}

// Conn.ack_or_loss_max_data records the fate of a MAX_DATA frame.
function (mutable c: &Conn).ack_or_loss_max_data(pnum: PacketNumber, fate: PacketFate) {
    c.streams.inflow.sent.ack_latest_or_loss(pnum, fate)
}

// ConnOutflow tracks connection-level flow control for data sent by us to the peer.
struct ConnOutflow {
    max: int64,
    used: int64,
}

// ConnOutflow.set_max_data updates the connection-level flow control limit
// with the initial limit conveyed in transport parameters
// or an update from a MAX_DATA frame.
function (mutable f: &ConnOutflow).set_max_data(max_data: int64) {
    f.max = max(f.max, max_data)
}

// ConnOutflow.avail returns the number of connection-level flow control bytes available.
function (f: &ConnOutflow).avail() -> int64 {
    return f.max - f.used
}

// ConnOutflow.consume records consumption of n bytes of flow.
function (mutable f: &ConnOutflow).consume(n: int64) {
    f.used += n
}
