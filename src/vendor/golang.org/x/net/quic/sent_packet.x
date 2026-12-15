// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/vendor/golang.org/x/net/quic/sent_packet.x
module quic

import sync
import time
import "golang.org/x/net/internal/quic/quicwire"

// A sentPacket tracks state related to an in-flight packet we sent,
// to be committed when the peer acks it or resent if the packet is lost.
struct SentPacket {
    num: PacketNumber,
    size: integer,
    time: time::Time,
    ptype: PacketType,
    state: SentPacketState,
    ack_eliciting: boolean,
    in_flight: boolean,
    b: [byte],
    n: integer,
}

type SentPacketState = uint8

const SENT_PACKET_SENT: SentPacketState = 0

const SENT_PACKET_ACKED: SentPacketState = 1

const SENT_PACKET_LOST: SentPacketState = 2

const SENT_PACKET_UNSENT: SentPacketState = 3

let mutable sent_pool = sync::Pool { new: function() -> any {
    return &SentPacket {}
} }

function new_sent_packet() -> &SentPacket {
    let mutable sent = assert_as<&SentPacket>(sent_pool.get())
    sent.reset()
    return sent
}

// SentPacket.recycle returns a sentPacket to the pool.
function (sent: &SentPacket).recycle() {
    sent_pool.put(sent)
}

function (mutable sent: &SentPacket).reset() {
    *sent = SentPacket { b: sent.b[..<0] }
}

// SentPacket.mark_ack_eliciting marks the packet as containing an ack-eliciting frame.
function (mutable sent: &SentPacket).mark_ack_eliciting() {
    sent.ack_eliciting = true
    sent.in_flight = true
}

function (mutable sent: &SentPacket).append_non_ack_eliciting_frame(frame_type: byte) {
    sent.b = sent.b.appending(frame_type)
}

function (mutable sent: &SentPacket).append_ack_eliciting_frame(frame_type: byte) {
    sent.ack_eliciting = true
    sent.in_flight = true
    sent.b = sent.b.appending(frame_type)
}

function (mutable sent: &SentPacket).append_int(v: uint64) {
    sent.b = quicwire::append_varint(sent.b, v)
}

function (mutable sent: &SentPacket).append_off_and_size(start: int64, size: integer) {
    sent.b = quicwire::append_varint(sent.b, start as uint64)
    sent.b = quicwire::append_varint(sent.b, size as uint64)
}

function (mutable sent: &SentPacket).next() -> byte {
    let f = sent.b[sent.n]
    sent.n += 1
    return f
}

function (mutable sent: &SentPacket).next_int() -> uint64 {
    let (v, n) = quicwire::consume_varint(sent.b[sent.n..])
    sent.n += n
    return v
}

function (mutable sent: &SentPacket).next_range() -> (int64, int64) {
    let mutable start: int64 = 0
    let mutable end: int64 = 0
    start = sent.next_int() as int64
    end = start + (sent.next_int() as int64)
    return (start, end)
}

function (sent: &SentPacket).done() -> boolean {
    return sent.n == sent.b.length()
}
