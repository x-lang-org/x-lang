// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/runtime/syscall/linux/syscall_linux_test.go
module linux_test

import internal.runtime.syscall.linux
import testing
import unsafe as _

//go:linkname test_epollctl_error_sign internal/runtime/syscall/linux.TestEpollctlErrorSign
export function test_epollctl_error_sign(mutable t: &testing::T) {
    let v = linux::epoll_ctl(-1, 1, -1, &linux::EpollEvent {})
    const EBADF = 0x09
    if v != EBADF {
        t.errorf("epollctl = %v, want %v", v, EBADF)
    }
}
