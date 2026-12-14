// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !quicbasicnet && (darwin || linux)

// Translated from go1.27.5 src/vendor/golang.org/x/net/quic/udp_msg.go
module quic

import encoding.binary
import net
import net.netip
import sync
import syscall
import unsafe

struct NetUDPConn {
    c: &net::UDPConn,
    local_addr_field: netip::AddrPort,
}

function new_net_udp_conn(mutable uc: &net::UDPConn) -> (&NetUDPConn, Error) {
    let (mutable a, _) = try_as<&net::UDPAddr>(uc.conn.local_addr())
    let mutable local_addr = a.addr_port()
    if local_addr.addr().is_unspecified() {
        local_addr = netip::addr_port_from(netip::Addr {}, local_addr.port())
    }
    let (sc, err) = uc.syscall_conn()
    if err != nil {
        return (nil, err)
    }
    sc.control(function(fd: uintptr) {
        syscall::setsockopt_int(fd as integer, syscall::IPPROTO_IP, IP_RECVTOS, 1)
        syscall::setsockopt_int(fd as integer, syscall::IPPROTO_IPV6, syscall::IPV6_RECVTCLASS, 1)
        if not local_addr.is_valid() {
            syscall::setsockopt_int(fd as integer, syscall::IPPROTO_IP, syscall::IP_PKTINFO, 1)
            syscall::setsockopt_int(fd as integer, syscall::IPPROTO_IPV6, IPV6_RECVPKTINFO, 1)
        }
    })
    return (&NetUDPConn { c: uc, local_addr_field: local_addr }, nil)
}

export function (mutable c: &NetUDPConn).close() -> Error {
    return c.c.conn.close()
}

export function (mutable c: &NetUDPConn).local_addr() -> netip::AddrPort {
    let (mutable a, _) = try_as<&net::UDPAddr>(c.c.conn.local_addr())
    return a.addr_port()
}

export function (mutable c: &NetUDPConn).read(f: (&Datagram) -> unit) {
    const IN_PKTINFO_SIZE = 12
    const IN6_PKTINFO_SIZE = 20
    const IP_TOS_SIZE = 4
    const IPV6_TCLASS_SIZE = 4
    let control = ([byte])::with_length(0 + syscall::cmsg_space(IN_PKTINFO_SIZE) + syscall::cmsg_space(IN6_PKTINFO_SIZE) + syscall::cmsg_space(IP_TOS_SIZE) + syscall::cmsg_space(IPV6_TCLASS_SIZE))
    loop {
        let mutable d = new_datagram()
        let (n, control_len, _, peer_addr, err) = c.c.read_msg_udp_addr_port(d.b, control)
        if err != nil {
            return
        }
        if n == 0 {
            continue
        }
        d.local_addr = c.local_addr_field
        d.peer_addr = unmap_addr_port(peer_addr)
        d.b = d.b[..<n]
        parse_control(d, control[..<control_len])
        f(d)
    }
}

let mutable cmsg_pool = sync::Pool { new: function() -> any {
    return &([byte])::zero()
} }

export function (mutable c: &NetUDPConn).write(dgram: Datagram) -> Error {
    let mutable controlp = assert_as<&[byte]>(cmsg_pool.get())
    let mutable control = *controlp
    defer function() {
        *controlp = control[..<0]
        cmsg_pool.put(controlp)
    }()
    let local_ip = dgram.local_addr.addr()
    if local_ip.is_valid() {
        if local_ip.is4() {
            control = append_cmsg_ip_source_addr_v4(control, local_ip)
        } else {
            control = append_cmsg_ip_source_addr_v6(control, local_ip)
        }
    }
    if dgram.ecn != ECN_NOT_ECT {
        if dgram.peer_addr.addr().is4() {
            control = append_cmsg_ec_nv4(control, dgram.ecn)
        } else {
            control = append_cmsg_ec_nv6(control, dgram.ecn)
        }
    }
    let (_, _, err) = c.c.write_msg_udp_addr_port(dgram.b, control, dgram.peer_addr)
    return err
}

function parse_control(mutable d: &Datagram, control: [byte]) {
    let (msgs, err) = syscall::parse_socket_control_message(control)
    if err != nil {
        return
    }
    for m in msgs {
        when m.header.level is {
            syscall::IPPROTO_IP => {
                when m.header.type is {
                    syscall::IP_TOS | IP_RECVTOS => {
                        {
                            let (ecn, ok) = parse_iptos(m.data)
                            if ok {
                                d.ecn = ecn
                            }
                        }
                    }
                    syscall::IP_PKTINFO => {
                        {
                            let (a, ok) = parse_in_pktinfo(m.data)
                            if ok {
                                d.local_addr = netip::addr_port_from(a, d.local_addr.port())
                            }
                        }
                    }
                }
            }
            syscall::IPPROTO_IPV6 => {
                when m.header.type is {
                    syscall::IPV6_TCLASS => {
                        {
                            let (ecn, ok) = parse_i_pv6_tclass(m.data)
                            if ok {
                                d.ecn = ecn
                            }
                        }
                    }
                    IPV6_PKTINFO => {
                        {
                            let (a, ok) = parse_in6_pktinfo(m.data)
                            if ok {
                                d.local_addr = netip::addr_port_from(a, d.local_addr.port())
                            }
                        }
                    }
                }
            }
        }
    }
}

function parse_i_pv6_tclass(b: [byte]) -> (EcnBits, boolean) {
    if b.length() != 4 {
        return (0, false)
    }
    return ((binary::native_endian.little_endian.uint32(b) & ECN_MASK) as EcnBits, true)
}

function append_cmsg_ec_nv6(mutable b: [byte], ecn: EcnBits) -> [byte] {
    let mutable data: [byte] = nil
    (b, data) = append_cmsg(b, syscall::IPPROTO_IPV6, syscall::IPV6_TCLASS, 4)
    binary::native_endian.little_endian.put_uint32(data, ecn as uint32)
    return b
}

// parse_in_pktinfo returns the destination address from an IP_PKTINFO.
function parse_in_pktinfo(b: [byte]) -> (netip::Addr, boolean) {
    if b.length() != 12 {
        return (netip::Addr {}, false)
    }
    return (netip::addr_from4(b[8..][..<4] as [byte; 4]), true)
}

// append_cmsg_ip_source_addr_v4 appends an IP_PKTINFO setting the source address
// for an outbound datagram.
function append_cmsg_ip_source_addr_v4(mutable b: [byte], src: netip::Addr) -> [byte] {
    let mutable data: [byte] = nil
    (b, data) = append_cmsg(b, syscall::IPPROTO_IP, syscall::IP_PKTINFO, 12)
    let ip = src.as4()
    data[4..].copy_from(ip[..])
    return b
}

// parse_in6_pktinfo returns the destination address from an IPV6_PKTINFO.
function parse_in6_pktinfo(b: [byte]) -> (netip::Addr, boolean) {
    if b.length() != 20 {
        return (netip::Addr {}, false)
    }
    return (netip::addr_from16(b[..<16] as [byte; 16]).unmap(), true)
}

// append_cmsg_ip_source_addr_v6 appends an IPV6_PKTINFO setting the source address
// for an outbound datagram.
function append_cmsg_ip_source_addr_v6(mutable b: [byte], src: netip::Addr) -> [byte] {
    let mutable data: [byte] = nil
    (b, data) = append_cmsg(b, syscall::IPPROTO_IPV6, IPV6_PKTINFO, 20)
    let ip = src.as16()
    data[0..].copy_from(ip[..])
    return b
}

// append_cmsg appends a cmsg with the given level, type, and size to b.
// It returns the new buffer, and the data section of the cmsg.
function append_cmsg(mutable b: [byte], level: int32, typ: int32, size: integer) -> ([byte], [byte]) {
    let off = b.length()
    b = b.extend(([byte])::with_length(syscall::cmsg_space(size)))
    let mutable h = (&b[off]) as unsafe::Pointer as &syscall::Cmsghdr
    h.level = level
    h.type = typ
    h.set_len(syscall::cmsg_len(size))
    return (b, b[off + syscall::cmsg_space(0)..][..<size])
}
