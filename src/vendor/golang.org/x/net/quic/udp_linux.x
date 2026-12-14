// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build linux

// Translated from go1.27.5 src/vendor/golang.org/x/net/quic/udp_linux.go
module quic

import syscall

const IP_RECVTOS = syscall::IP_RECVTOS

const IPV6_RECVPKTINFO = syscall::IPV6_RECVPKTINFO

const IPV6_PKTINFO = syscall::IPV6_PKTINFO

const UDP_ECN_SUPPORT = true

const UDP_INVALID_LOCAL_ADDR_IS_ERROR = false

function parse_iptos(b: [byte]) -> (EcnBits, boolean) {
    if b.length() != 1 {
        return (0, false)
    }
    return ((b[0] & ECN_MASK) as EcnBits, true)
}

function append_cmsg_ec_nv4(mutable b: [byte], ecn: EcnBits) -> [byte] {
    let mutable data: [byte] = nil
    (b, data) = append_cmsg(b, syscall::IPPROTO_IP, syscall::IP_TOS, 1)
    data[0] = ecn as byte
    return b
}
