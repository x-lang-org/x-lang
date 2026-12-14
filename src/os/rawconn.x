// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !plan9

// Translated from go1.27.5 src/os/rawconn.go
module os

import runtime
import unsafe as _

// RawConn implements syscall.RawConn.
struct RawConn {
    file: &File,
}

export function (mutable c: &RawConn).control(f: (uintptr) -> unit) -> Error {
    {
        let err = c.file.check_valid("SyscallConn.Control")
        if err != nil {
            return err
        }
    }
    let err = c.file.file.pfd.raw_control(f)
    runtime::keep_alive(c.file)
    return err
}

export function (mutable c: &RawConn).read(f: (uintptr) -> boolean) -> Error {
    {
        let err = c.file.check_valid("SyscallConn.Read")
        if err != nil {
            return err
        }
    }
    let err = c.file.file.pfd.raw_read(f)
    runtime::keep_alive(c.file)
    return err
}

export function (mutable c: &RawConn).write(f: (uintptr) -> boolean) -> Error {
    {
        let err = c.file.check_valid("SyscallConn.Write")
        if err != nil {
            return err
        }
    }
    let err = c.file.file.pfd.raw_write(f)
    runtime::keep_alive(c.file)
    return err
}

//go:linkname new_raw_conn os.newRawConn
function new_raw_conn(file: &File) -> (&RawConn, Error) {
    return (&RawConn { file: file }, nil)
}
