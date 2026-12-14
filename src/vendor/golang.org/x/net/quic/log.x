// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/vendor/golang.org/x/net/quic/log.go
module quic

import fmt
import os
import strings

let mutable log_packets: boolean = false

// Parse GODEBUG settings.
// GODEBUG=quiclogpackets=1 -- log every packet sent and received.
function init() {
    let mutable s = os::getenv("GODEBUG")
    while s.length() > 0 {
        let mutable opt: string = ""
        (opt, s, _) = strings::cut(s, ",")
        when opt is {
            "quiclogpackets=1" => {
                log_packets = true
            }
        }
    }
}

function log_inbound_long_packet(mutable c: &Conn, p: LongPacket) {
    if not log_packets {
        return
    }
    let prefix = c.string()
    fmt::printf("%v recv %v %v\n", prefix, p.ptype, p.num)
    log_frames(prefix + "   <- ", p.payload)
}

function log_inbound_short_packet(mutable c: &Conn, p: ShortPacket) {
    if not log_packets {
        return
    }
    let prefix = c.string()
    fmt::printf("%v recv 1-RTT %v\n", prefix, p.num)
    log_frames(prefix + "   <- ", p.payload)
}

function log_sent_packet(mutable c: &Conn, ptype: PacketType, pnum: PacketNumber, src: [byte], dst: [byte], payload: [byte]) {
    if not log_packets or payload.length() == 0 {
        return
    }
    let prefix = c.string()
    fmt::printf("%v send %v %v\n", prefix, ptype, pnum)
    log_frames(prefix + "   -> ", payload)
}

function log_frames(prefix: string, mutable payload: [byte]) {
    while payload.length() > 0 {
        let (f, n) = parse_debug_frame(payload)
        if n < 0 {
            fmt::printf("%vBAD DATA\n", prefix)
            break
        }
        payload = payload[n..]
        fmt::printf("%v%v\n", prefix, f)
    }
}
