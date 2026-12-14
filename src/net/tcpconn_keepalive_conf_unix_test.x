// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build aix || dragonfly || freebsd || illumos || linux || netbsd

// Translated from go1.27.5 src/net/tcpconn_keepalive_conf_unix_test.go
module net

import syscall
import testing

const SYSCALL_TCP_KEEPIDLE = syscall::TCP_KEEPIDLE

const SYSCALL_TCP_KEEPCNT = syscall::TCP_KEEPCNT

const SYSCALL_TCP_KEEPINTVL = syscall::TCP_KEEPINTVL

alias FdType = integer

function maybe_skip_keep_alive_test(_: &testing::T) {
}
