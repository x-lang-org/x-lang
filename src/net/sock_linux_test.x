// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/net/sock_linux_test.x
module net

import internal.syscall.unix
import testing

export function test_max_ack_backlog(mutable t: &testing::T) {
    let n = 196602
    let backlog = max_ack_backlog(n)
    let mutable expected = (1 << 16) - 1
    if unix::kernel_version_ge(4, 1) {
        expected = n
    }
    if backlog != expected {
        t.fatalf("sk_max_ack_backlog mismatch, got %d, want %d", backlog, expected)
    }
}
