// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix

// Translated from go1.27.5 src/net/file_unix.go
module net

import internal.poll
import os
import syscall

const SO_TYPE = syscall::SO_TYPE

function dup_file_socket(mutable f: &os::File) -> (integer, Error) {
    let (s, call, mutable err) = poll::dup_close_on_exec(f.fd() as integer)
    if err != nil {
        if call != "" {
            err = os::new_syscall_error(call, err)
        }
        return (-1, err)
    }
    {
        let err = syscall::set_nonblock(s, true)
        if err != nil {
            poll::close_func(s)
            return (-1, os::new_syscall_error("setnonblock", err))
        }
    }
    return (s, nil)
}
