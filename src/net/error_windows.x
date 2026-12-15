// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/net/error_windows.x
module net

import syscall

function is_conn_error(err: Error) -> boolean {
    {
        let (se, ok) = try_as<syscall::Errno>(err)
        if ok {
            return se == syscall::WSAECONNRESET or se == syscall::WSAECONNABORTED
        }
    }
    return false
}
