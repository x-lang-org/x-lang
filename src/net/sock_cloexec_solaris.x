// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file implements sysSocket for platforms that provide a fast path for
// setting SetNonblock and CloseOnExec, but don't necessarily support it.
// Support for SOCK_* flags as part of the type parameter was added to Oracle
// Solaris in the 11.4 release. Thus, on releases prior to 11.4, we fall back
// to the combination of socket(3c) and fcntl(2).

// Translated from go1.27.5 src/net/sock_cloexec_solaris.go
module net

import internal.poll
import internal.syscall.unix
import os
import syscall

// Wrapper around the socket system call that marks the returned file
// descriptor as nonblocking and close-on-exec.
function sys_socket(family: integer, sotype: integer, proto: integer) -> (integer, Error) {
    if unix::support_sock_nonblock_cloexec() {
        let (s, err) = socket_func(family, sotype | syscall::SOCK_NONBLOCK | syscall::SOCK_CLOEXEC, proto)
        if err != nil {
            return (-1, os::new_syscall_error("socket", err))
        }
        return (s, nil)
    }
    syscall::fork_lock.r_lock()
    let (s, mutable err) = socket_func(family, sotype, proto)
    if err == nil {
        syscall::close_on_exec(s)
    }
    syscall::fork_lock.r_unlock()
    if err != nil {
        return (-1, os::new_syscall_error("socket", err))
    }
    {
        err = syscall::set_nonblock(s, true)
        if err != nil {
            poll::close_func(s)
            return (-1, os::new_syscall_error("setnonblock", err))
        }
    }
    return (s, nil)
}
