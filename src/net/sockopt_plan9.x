// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/sockopt_plan9.go
module net

import syscall

function set_keep_alive(mutable fd: &NetFD, keepalive: boolean) -> Error {
    if keepalive {
        let (_, e) = fd.ctl.write_at("keepalive" as [byte], 0)
        return e
    }
    return nil
}

function set_linger(fd: &NetFD, sec: integer) -> Error {
    return syscall::eplan9
}
