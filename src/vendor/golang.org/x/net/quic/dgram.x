// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/vendor/golang.org/x/net/quic/dgram.go
module quic

import net.netip
import sync

struct Datagram {
    b: [byte],
    local_addr: netip::AddrPort,
    peer_addr: netip::AddrPort,
    ecn: EcnBits,
}

// Explicit Congestion Notification bits.
// https://www.rfc-editor.org/rfc/rfc3168.html#section-5
type EcnBits = byte

const ECN_MASK = 0b000000_11

const ECN_NOT_ECT = 0b000000_00

const ECN_ECT1 = 0b000000_01

const ECN_ECT0 = 0b000000_10

const ECN_CE = 0b000000_11

let mutable datagram_pool = sync::Pool { new: function() -> any {
    return &Datagram { b: ([byte])::with_length(MAX_UDP_PAYLOAD_SIZE) }
} }

function new_datagram() -> &Datagram {
    let mutable m = assert_as<&Datagram>(datagram_pool.get())
    *m = Datagram { b: m.b[..<m.b.capacity()] }
    return m
}

function (m: &Datagram).recycle() {
    if m.b.capacity() != MAX_UDP_PAYLOAD_SIZE {
        return
    }
    datagram_pool.put(m)
}
