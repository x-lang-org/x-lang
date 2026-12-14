// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build quicbasicnet || !(darwin || linux)

// Translated from go1.27.5 src/vendor/golang.org/x/net/quic/udp_other.go
module quic

import net
import net.netip

const UDP_ECN_SUPPORT = false

const UDP_INVALID_LOCAL_ADDR_IS_ERROR = false

struct NetUDPConn {
    c: &net::UDPConn,
}

function new_net_udp_conn(uc: &net::UDPConn) -> (&NetUDPConn, Error) {
    return (&NetUDPConn { c: uc }, nil)
}

export function (mutable c: &NetUDPConn).close() -> Error {
    return c.c.conn.close()
}

export function (mutable c: &NetUDPConn).local_addr() -> netip::AddrPort {
    let (mutable a, _) = try_as<&net::UDPAddr>(c.c.conn.local_addr())
    return a.addr_port()
}

export function (mutable c: &NetUDPConn).read(f: (&Datagram) -> unit) {
    loop {
        let mutable dgram = new_datagram()
        let (n, peer_addr, err) = c.c.read_from_udp_addr_port(dgram.b)
        if err != nil {
            return
        }
        if n == 0 {
            continue
        }
        dgram.peer_addr = unmap_addr_port(peer_addr)
        dgram.b = dgram.b[..<n]
        f(dgram)
    }
}

export function (mutable c: &NetUDPConn).write(dgram: Datagram) -> Error {
    let (_, err) = c.c.write_to_udp_addr_port(dgram.b, dgram.peer_addr)
    return err
}
