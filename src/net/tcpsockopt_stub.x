// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build js || wasip1

// Translated from go1.27.5 src/net/tcpsockopt_stub.go
module net

import syscall
import time

function set_no_delay(fd: &NetFD, no_delay: boolean) -> Error {
    return syscall::ENOPROTOOPT
}

function set_keep_alive_idle(fd: &NetFD, d: time::Duration) -> Error {
    return syscall::ENOPROTOOPT
}

function set_keep_alive_interval(fd: &NetFD, d: time::Duration) -> Error {
    return syscall::ENOPROTOOPT
}

function set_keep_alive_count(fd: &NetFD, n: integer) -> Error {
    return syscall::ENOPROTOOPT
}
