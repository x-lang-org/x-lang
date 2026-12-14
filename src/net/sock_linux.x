// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/sock_linux.go
module net

import internal.syscall.unix
import syscall

// Linux stores the backlog as:
// - uint16 in kernel version < 4.1,
// - uint32 in kernel version >= 4.1
// Truncate number to avoid wrapping.
// See issue 5030 and 41470.
function max_ack_backlog(mutable n: integer) -> integer {
    let mutable size = 16
    if unix::kernel_version_ge(4, 1) {
        size = 32
    }
    let max: uint = (1 << size) - 1
    if n as uint > max {
        n = max as integer
    }
    return n
}

function max_listener_backlog() -> integer {
    let (mutable fd, err) = open("/proc/sys/net/core/somaxconn")
    if err != nil {
        return syscall::SOMAXCONN
    }
    defer fd.close()
    let (l, mutable ok) = fd.read_line()
    if not ok {
        return syscall::SOMAXCONN
    }
    let f = get_fields(l)
    let mutable n: integer = 0
    (n, _, ok) = dtoi(f[0])
    if n == 0 or not ok {
        return syscall::SOMAXCONN
    }
    if n > (1 << 16) - 1 {
        return max_ack_backlog(n)
    }
    return n
}
