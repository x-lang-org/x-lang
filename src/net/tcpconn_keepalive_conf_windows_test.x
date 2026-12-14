// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build windows

// X 0.0.1 — src/net/tcpconn_keepalive_conf_windows_test.x
module net

import internal.syscall.windows
import syscall
import testing

const SYSCALL_TCP_KEEPIDLE = windows::TCP_KEEPIDLE

const SYSCALL_TCP_KEEPCNT = windows::TCP_KEEPCNT

const SYSCALL_TCP_KEEPINTVL = windows::TCP_KEEPINTVL

alias FdType = syscall::Handle

function maybe_skip_keep_alive_test(mutable t: &testing::T) {
    if not windows::support_tcp_keep_alive_idle() or not windows::support_tcp_keep_alive_interval() or not windows::support_tcp_keep_alive_count() {
        t.skip("skipping on windows")
    }
}
