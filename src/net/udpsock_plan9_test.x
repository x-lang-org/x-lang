// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/udpsock_plan9_test.go
module net

import internal.testenv
import runtime
import testing

export function test_listen_multicast_udp(mutable t: &testing::T) {
    testenv::must_have_external_network(t)
    let (ifcs, mutable err) = interfaces()
    if err != nil {
        t.common.skip(err.error())
    }
    if ifcs.length() == 0 {
        t.common.skip("no network interfaces found")
    }
    let mutable mifc: &Interface = nil
    for ifc in ifcs {
        if (ifc.flags & FLAG_UP) | FLAG_MULTICAST != FLAG_UP | FLAG_MULTICAST {
            continue
        }
        mifc = &ifc
        break
    }
    if mifc == nil {
        t.common.skipf("no multicast interfaces found")
    }
    let mutable c1: &UDPConn = nil
    (c1, err) = listen_multicast_udp("udp4", mifc, &UDPAddr { ip: parse_ip("224.0.0.254") })
    if err != nil {
        t.common.fatalf("multicast not working on %s: %v", runtime::GOOS, err)
    }
    let c1addr = assert_as<&UDPAddr>(c1.conn.local_addr())
    if err != nil {
        t.common.fatal(err)
    }
    defer c1.conn.close()
    let mutable c2: &UDPConn = nil
    (c2, err) = listen_udp("udp4", &UDPAddr { ip: i_pv4zero, port: 0 })
    let c2addr = assert_as<&UDPAddr>(c2.conn.local_addr())
    if err != nil {
        t.common.fatal(err)
    }
    defer c2.conn.close()
    let mutable n: integer = 0
    (n, err) = c2.write_to_udp("data" as [byte], c1addr)
    if err != nil {
        t.common.fatal(err)
    }
    if n != 4 {
        t.common.fatalf("got %d; want 4", n)
    }
    (n, err) = c1.write_to_udp("data" as [byte], c2addr)
    if err != nil {
        t.common.fatal(err)
    }
    if n != 4 {
        t.common.fatalf("got %d; want 4", n)
    }
}
