// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/vendor/golang.org/x/net/quic/ping.go
module quic

import time

function (mutable c: &Conn).ping(space: NumberSpace) {
    c.send_msg(function(now: time::Time, mutable c: &Conn) {
        c.test_send_ping.set_unsent()
        c.test_send_ping_space = space
    })
}
