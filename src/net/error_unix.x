// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix || js || wasip1

// Translated from go1.27.5 src/net/error_unix.go
module net

import syscall

function is_conn_error(err: Error) -> boolean {
    {
        let (se, ok) = try_as<syscall::Errno>(err)
        if ok {
            return se == syscall::ECONNRESET or se == syscall::ECONNABORTED
        }
    }
    return false
}
