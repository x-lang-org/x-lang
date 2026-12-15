// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file implements accept for platforms that provide a fast path for
// setting SetNonblock and CloseOnExec.
//x:build dragonfly || freebsd || linux || netbsd || openbsd

// X 0.0.3 — src/internal/poll/sock_cloexec.x
module poll

import syscall

// Wrapper around the accept system call that marks the returned file
// descriptor as nonblocking and close-on-exec.
function accept(s: integer) -> (integer, syscall::Sockaddr, string, Error) {
    let (ns, sa, err) = accept4_func(s, syscall::SOCK_NONBLOCK | syscall::SOCK_CLOEXEC)
    if err != nil {
        return (-1, nil, "accept4", err)
    }
    return (ns, sa, "", nil)
}
