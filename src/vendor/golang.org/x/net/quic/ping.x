// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/vendor/golang.org/x/net/quic/ping.x
module quic

import time

function (mutable c: &Conn).ping(space: NumberSpace) {
    c.send_msg(function(now: time::Time, mutable c: &Conn) {
        c.test_send_ping.set_unsent()
        c.test_send_ping_space = space
    })
}
