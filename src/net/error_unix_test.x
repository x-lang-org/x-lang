// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !plan9 && !windows

// Translated from go1.27.5 src/net/error_unix_test.go
module net

import errors
import os
import syscall

let err_op_not_supported = syscall::EOPNOTSUPP

let aborted_conn_request_errors: [Error] = [syscall::ECONNABORTED]

function is_platform_error(err: Error) -> boolean {
    let (_, ok) = try_as<syscall::Errno>(err)
    return ok
}

function same_platform_error(mutable err: Error, want: Error) -> boolean {
    {
        let (op, ok) = try_as<&OpError>(err)
        if ok {
            err = op.err
        }
    }
    {
        let (sys, ok) = try_as<&os::SyscallError>(err)
        if ok {
            err = sys.err
        }
    }
    return err == want
}

function is_enobufs(err: Error) -> boolean {
    return errors::is(err, syscall::ENOBUFS)
}
