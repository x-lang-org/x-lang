// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build unix || windows

// X 0.0.1 — src/net/tcpsockopt_posix.x
module net

import runtime
import syscall

function set_no_delay(mutable fd: &NetFD, no_delay: boolean) -> Error {
    let err = fd.pfd.setsockopt_int(syscall::IPPROTO_TCP, syscall::TCP_NODELAY, boolint(no_delay))
    runtime::keep_alive(fd)
    return wrap_syscall_error("setsockopt", err)
}
