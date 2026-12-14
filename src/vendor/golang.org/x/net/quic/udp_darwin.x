// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build darwin

// Translated from go1.27.5 src/vendor/golang.org/x/net/quic/udp_darwin.go
module quic

import encoding.binary
import syscall

const IP_RECVTOS = 0x1b

const IPV6_RECVPKTINFO = 0x3d

const IPV6_PKTINFO = 0x2e

const UDP_ECN_SUPPORT = true

const UDP_INVALID_LOCAL_ADDR_IS_ERROR = true

function parse_iptos(b: [byte]) -> (EcnBits, boolean) {
    if b.length() != 1 {
        return (0, false)
    }
    return ((b[0] & ECN_MASK) as EcnBits, true)
}

function append_cmsg_ec_nv4(mutable b: [byte], ecn: EcnBits) -> [byte] {
    let mutable data: [byte] = nil
    (b, data) = append_cmsg(b, syscall::IPPROTO_IP, syscall::IP_TOS, 4)
    binary::native_endian.little_endian.put_uint32(data, ecn as uint32)
    return b
}
