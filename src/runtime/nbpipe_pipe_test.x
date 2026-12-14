// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build aix || darwin

// Translated from go1.27.5 src/runtime/nbpipe_pipe_test.go
module runtime_test

import runtime
import syscall
import testing
import unsafe as _

//go:linkname test_set_nonblock runtime.TestSetNonblock
export function test_set_nonblock(mutable t: &testing::T) {
    t.parallel()
    let (r, w, errno) = runtime::pipe()
    if errno != 0 {
        t.fatal(errno as syscall::Errno)
    }
    defer function() {
        runtime::close(r)
        runtime::close(w)
    }()
    check_is_pipe(t, r, w)
    runtime::set_nonblock(r)
    runtime::set_nonblock(w)
    check_nonblocking(t, r, "reader")
    check_nonblocking(t, w, "writer")
    runtime::closeonexec(r)
    runtime::closeonexec(w)
    check_closeonexec(t, r, "reader")
    check_closeonexec(t, w, "writer")
}
