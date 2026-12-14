// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build wasip1

// Translated from go1.27.5 src/net/fd_wasip1.go
module net

import syscall

function (mutable fd: &NetFD).close_read() -> Error {
    if fd.fake_net_fd != nil {
        return fd.fake_net_fd.close_read()
    }
    return fd.shutdown(syscall::SHUT_RD)
}

function (mutable fd: &NetFD).close_write() -> Error {
    if fd.fake_net_fd != nil {
        return fd.fake_net_fd.close_write()
    }
    return fd.shutdown(syscall::SHUT_WR)
}
