// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Fake networking for js/wasm. It is intended to allow tests of other package to pass.
//go:build js

// Translated from go1.27.5 src/net/fd_js.go
module net

import os
import syscall

function (mutable fd: &NetFD).close_read() -> Error {
    if fd.fake_net_fd != nil {
        return fd.fake_net_fd.close_read()
    }
    return os::new_syscall_error("closeRead", syscall::ENOTSUP)
}

function (mutable fd: &NetFD).close_write() -> Error {
    if fd.fake_net_fd != nil {
        return fd.fake_net_fd.close_write()
    }
    return os::new_syscall_error("closeRead", syscall::ENOTSUP)
}
