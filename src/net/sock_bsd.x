// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build darwin || dragonfly || freebsd || netbsd || openbsd

// Translated from go1.27.5 src/net/sock_bsd.go
module net

import runtime
import syscall

function max_listener_backlog() -> integer {
    let mutable n: uint32 = 0
    let mutable err: Error = nil
    when runtime::GOOS is {
        "darwin" | "ios" => {
            (n, err) = syscall::sysctl_uint32("kern.ipc.somaxconn")
        }
        "freebsd" => {
            (n, err) = syscall::sysctl_uint32("kern.ipc.soacceptqueue")
        }
        "netbsd" => {
        }
        "openbsd" => {
            (n, err) = syscall::sysctl_uint32("kern.somaxconn")
        }
    }
    if n == 0 or err != nil {
        return syscall::SOMAXCONN
    }
    if n > (1 << 16) - 1 {
        n = (1 << 16) - 1
    }
    return n as integer
}
