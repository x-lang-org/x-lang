// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/vendor/golang.org/x/net/quic/udp.go
module quic

import net.netip

// unmap_addr_port returns a with any IPv4-mapped IPv6 address prefix removed.
function unmap_addr_port(a: netip::AddrPort) -> netip::AddrPort {
    if a.addr().is4_in6() {
        return netip::addr_port_from(a.addr().unmap(), a.port())
    }
    return a
}
