// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/tcpsockopt_openbsd.go
module net

import syscall
import time

function set_keep_alive_idle(_: &NetFD, d: time::Duration) -> Error {
    if d < 0 {
        return nil
    }
    return syscall::ENOPROTOOPT
}

function set_keep_alive_interval(_: &NetFD, d: time::Duration) -> Error {
    if d < 0 {
        return nil
    }
    return syscall::ENOPROTOOPT
}

function set_keep_alive_count(_: &NetFD, n: integer) -> Error {
    if n < 0 {
        return nil
    }
    return syscall::ENOPROTOOPT
}
