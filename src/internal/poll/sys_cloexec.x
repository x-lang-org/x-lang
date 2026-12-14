// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file implements accept for platforms that do not provide a fast path for
// setting SetNonblock and CloseOnExec.
//go:build aix || darwin || (js && wasm) || wasip1

// Translated from go1.27.5 src/internal/poll/sys_cloexec.go
module poll

import syscall

// Wrapper around the accept system call that marks the returned file
// descriptor as nonblocking and close-on-exec.
function accept(s: integer) -> (integer, syscall::Sockaddr, string, Error) {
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
