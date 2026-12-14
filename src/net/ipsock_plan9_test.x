// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/ipsock_plan9_test.go
module net

import testing

export function test_tcp4_listen_zero(mutable t: &testing::T) {
    let (l, err) = listen("tcp4", "0.0.0.0:0")
    if err != nil {
        t.common.fatal(err)
    }
    defer l.close()
    {
        let a = l.addr()
        if is_not_i_pv4(a) {
            t.common.errorf("address does not contain IPv4: %v", a)
        }
    }
}

export function test_udp4_listen_zero(mutable t: &testing::T) {
    let (c, err) = listen_packet("udp4", "0.0.0.0:0")
    if err != nil {
        t.common.fatal(err)
    }
    defer c.close()
    {
        let a = c.local_addr()
        if is_not_i_pv4(a) {
            t.common.errorf("address does not contain IPv4: %v", a)
        }
    }
}
