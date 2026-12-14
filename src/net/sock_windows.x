// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/sock_windows.go
module net

import internal.syscall.windows
import os
import syscall

function max_listener_backlog() -> integer {
    return syscall::SOMAXCONN
}

function sys_socket(family: integer, sotype: integer, proto: integer) -> (syscall::Handle, Error) {
    let (s, err) = wsa_socket_func(family as int32, sotype as int32, proto as int32, nil, 0, windows::WSA_FLAG_OVERLAPPED | windows::WSA_FLAG_NO_HANDLE_INHERIT)
    if err != nil {
        return (syscall::INVALID_HANDLE, os::new_syscall_error("socket", err))
    }
    return (s, nil)
}
