// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file implements sysSocket for platforms that provide a fast path for
// setting SetNonblock and CloseOnExec.
//go:build dragonfly || freebsd || linux || netbsd || openbsd

// Translated from go1.27.5 src/net/sock_cloexec.go
module net

import os
import syscall

// Wrapper around the socket system call that marks the returned file
// descriptor as nonblocking and close-on-exec.
function sys_socket(family: integer, sotype: integer, proto: integer) -> (integer, Error) {
    let (s, err) = socket_func(family, sotype | syscall::SOCK_NONBLOCK | syscall::SOCK_CLOEXEC, proto)
    if err != nil {
        return (-1, os::new_syscall_error("socket", err))
    }
    return (s, nil)
}
