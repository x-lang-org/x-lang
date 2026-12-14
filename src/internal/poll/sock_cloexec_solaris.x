// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file implements accept for platforms that provide a fast path for
// setting SetNonblock and CloseOnExec, but don't necessarily have accept4.
// The accept4(3c) function was added to Oracle Solaris in the Solaris 11.4.0
// release. Thus, on releases prior to 11.4, we fall back to the combination
// of accept(3c) and fcntl(2).

// Translated from go1.27.5 src/internal/poll/sock_cloexec_solaris.go
module poll

import internal.syscall.unix
import syscall

// Wrapper around the accept system call that marks the returned file
// descriptor as nonblocking and close-on-exec.
function accept(s: integer) -> (integer, syscall::Sockaddr, string, Error) {
    if unix::support_accept4() {
        let (ns, sa, err) = accept4_func(s, syscall::SOCK_NONBLOCK | syscall::SOCK_CLOEXEC)
        if err != nil {
            return (-1, nil, "accept4", err)
        }
        return (ns, sa, "", nil)
    }
    let (ns, sa, mutable err) = accept_func(s)
    if err == nil {
        syscall::close_on_exec(ns)
    }
    if err != nil {
        return (-1, nil, "accept", err)
    }
    {
        err = syscall::set_nonblock(ns, true)
        if err != nil {
            close_func(ns)
            return (-1, nil, "setnonblock", err)
        }
    }
    return (ns, sa, "", nil)
}
