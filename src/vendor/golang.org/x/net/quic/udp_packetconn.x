// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/vendor/golang.org/x/net/quic/udp_packetconn.go
module quic

import net
import net.netip

// NetPacketConn is a packetConn implementation wrapping a net.PacketConn.
// This is mostly useful for tests, since PacketConn doesn't provide access to
// important features such as identifying the local address packets were received on.
struct NetPacketConn {
    c: net::PacketConn,
    local_addr_field: netip::AddrPort,
}

function new_net_packet_conn(pc: net::PacketConn) -> (&NetPacketConn, Error) {
    let (addr, err) = addr_port_from_addr(pc.local_addr())
    if err != nil {
        return (nil, err)
    }
    return (&NetPacketConn { c: pc, local_addr_field: addr }, nil)
}

export function (c: &NetPacketConn).close() -> Error {
    return c.c.close()
}

export function (c: &NetPacketConn).local_addr() -> netip::AddrPort {
    return c.local_addr_field
}

export function (c: &NetPacketConn).read(f: (&Datagram) -> unit) {
    loop {
        let mutable dgram = new_datagram()
        let (n, peer_addr, mutable err) = c.c.read_from(dgram.b)
        if err != nil {
            return
        }
        (dgram.peer_addr, err) = addr_port_from_addr(peer_addr)
        if err != nil {
            continue
        }
        dgram.b = dgram.b[..<n]
        f(dgram)
    }
}

export function (c: &NetPacketConn).write(dgram: Datagram) -> Error {
    let (_, err) = c.c.write_to(dgram.b, net::udp_addr_from_addr_port(dgram.peer_addr))
    return err
}

function addr_port_from_addr(addr: net::Addr) -> (netip::AddrPort, Error) {
    when addr is {
        &net::UDPAddr as a => {
            return (a.addr_port(), nil)
        }
    }
    return netip::parse_addr_port(addr.string())
}
