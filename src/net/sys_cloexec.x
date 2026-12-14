// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file implements sysSocket for platforms that do not provide a fast path
// for setting SetNonblock and CloseOnExec.
//go:build aix || darwin

// Translated from go1.27.5 src/net/sys_cloexec.go
module net

import internal.poll
import os
import syscall

// Wrapper around the socket system call that marks the returned file
// descriptor as nonblocking and close-on-exec.
function sys_socket(family: integer, sotype: integer, proto: integer) -> (integer, Error) {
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
