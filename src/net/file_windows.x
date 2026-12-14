// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/file_windows.go
module net

import internal.syscall.windows
import os
import syscall

const SO_TYPE = windows::SO_TYPE

function dup_socket(h: syscall::Handle) -> (syscall::Handle, Error) {
    let mutable info = syscall::WSAProtocolInfo {}
    let err = windows::wsa_duplicate_socket(h, syscall::getpid() as uint32, &info)
    if err != nil {
        return (0, err)
    }
    return windows::wsa_socket(-1, -1, -1, &info, 0, windows::WSA_FLAG_OVERLAPPED | windows::WSA_FLAG_NO_HANDLE_INHERIT)
}

function dup_file_socket(mutable f: &os::File) -> (syscall::Handle, Error) {
    f.fd()
    let (sc, mutable err) = f.syscall_conn()
    if err != nil {
        return (0, err)
    }
    let mutable h: syscall::Handle = 0
    let mutable syserr: Error = nil
    err = sc.control(function(fd: uintptr) {
        (h, syserr) = dup_socket(fd as syscall::Handle)
    })
    if err == nil {
        err = syserr
    }
    if err != nil {
        return (0, err)
    }
    return (h, nil)
}
