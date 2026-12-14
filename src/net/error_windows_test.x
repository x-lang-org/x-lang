// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/error_windows_test.go
module net

import errors
import syscall

let err_op_not_supported = syscall::EOPNOTSUPP

let aborted_conn_request_errors: [Error] = [syscall::ERROR_NETNAME_DELETED, syscall::WSAECONNRESET]

function is_platform_error(err: Error) -> boolean {
    let (_, ok) = try_as<syscall::Errno>(err)
    return ok
}

function is_enobufs(err: Error) -> boolean {
    return errors::is(err, syscall::ENOBUFS)
}
