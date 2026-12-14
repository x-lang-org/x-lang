// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/vendor/golang.org/x/net/quic/sent_packet_list.go
module quic

// A sentPacketList is a ring buffer of sentPackets.
// Processing an ack for a packet causes all older packets past a small threshold
// to be discarded (RFC 9002, Section 6.1.1), so the list of in-flight packets is
// not sparse and will contain at most a few acked/lost packets we no longer
// care about.
struct SentPacketList {
    next_num: PacketNumber,
    off: integer,
    size: integer,
    p: [&SentPacket],
}

// SentPacketList.start is the first packet in the list.
function (s: &SentPacketList).start() -> PacketNumber {
    return s.next_num - (s.size as PacketNumber)
}

// SentPacketList.end is one after the last packet in the list.
// If the list is empty, start == end.
function (s: &SentPacketList).end() -> PacketNumber {
    return s.next_num
}

// SentPacketList.discard clears the list.
function (mutable s: &SentPacketList).discard() {
    *s = SentPacketList {}
}

// SentPacketList.add appends a packet to the list.
function (mutable s: &SentPacketList).add(sent: &SentPacket) {
    if s.next_num != sent.num {
        panic("inserting out-of-order packet")
    }
    s.next_num += 1
    if s.size >= s.p.length() {
        s.grow()
    }
    let i = (s.off + s.size) % s.p.length()
    s.size += 1
    s.p[i] = sent
}

// SentPacketList.nth returns a packet by index.
function (s: &SentPacketList).nth(n: integer) -> &SentPacket {
    let index = (s.off + n) % s.p.length()
    return s.p[index]
}

// SentPacketList.num returns a packet by number.
// It returns nil if the packet is not in the list.
function (mutable s: &SentPacketList).num(num: PacketNumber) -> &SentPacket {
    let i = (num - s.start()) as integer
    if i < 0 or i >= s.size {
        return nil
    }
    return s.nth(i)
}

// SentPacketList.clean removes all acked or lost packets from the head of the list.
function (mutable s: &SentPacketList).clean() {
    while s.size > 0 {
        let mutable sent = s.p[s.off]
        if sent.state == SENT_PACKET_SENT {
            return
        }
        sent.recycle()
        s.p[s.off] = nil
        s.off = (s.off + 1) % s.p.length()
        s.size -= 1
    }
    s.off = 0
}

// SentPacketList.grow increases the buffer to hold more packaets.
function (mutable s: &SentPacketList).grow() {
    let mutable new_size = s.p.length() * 2
    if new_size == 0 {
        new_size = 64
    }
    let mutable p = ([&SentPacket])::with_length(new_size)
    {
        let mutable i = 0
        while i < s.size {
            p[i] = s.nth(i)
            i += 1
        }
    }
    s.p = p
    s.off = 0
}
