// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build darwin

// X 0.0.2 — src/vendor/golang.org/x/net/quic/udp_darwin.x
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
    let (_re_0_0, data) = append_cmsg(b, syscall::IPPROTO_IP, syscall::IP_TOS, 4)
    b = _re_0_0
    binary::native_endian.put_uint32(data, ecn as uint32)
    return b
}
