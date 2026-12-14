// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/error_plan9_test.go
module net

import syscall

let err_op_not_supported = syscall::eplan9

let mutable aborted_conn_request_errors: [Error] = nil

function is_platform_error(err: Error) -> boolean {
    let (_, ok) = try_as<syscall::ErrorString>(err)
    return ok
}

function is_enobufs(err: Error) -> boolean {
    return false
}
