// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// TCP socket options for plan9

// Translated from go1.27.5 src/net/tcpsockopt_plan9.go
module net

import internal.strconv
import syscall
import time

function set_no_delay(_: &NetFD, _: boolean) -> Error {
    return syscall::eplan9
}

// Set keep alive period.
function set_keep_alive_idle(mutable fd: &NetFD, d: time::Duration) -> Error {
    if d < 0 {
        return nil
    }
    let cmd = "keepalive " + strconv::itoa((d / time::MILLISECOND) as integer)
    let (_, e) = fd.ctl.write_at(cmd as [byte], 0)
    return e
}

function set_keep_alive_interval(_: &NetFD, d: time::Duration) -> Error {
    if d < 0 {
        return nil
    }
    return syscall::eplan9
}

function set_keep_alive_count(_: &NetFD, n: integer) -> Error {
    if n < 0 {
        return nil
    }
    return syscall::eplan9
}
