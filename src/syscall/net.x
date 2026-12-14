// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/syscall/net.go
module syscall

// A RawConn is a raw network connection.
export interface RawConn {
    function control(f: (uintptr) -> unit) -> Error
    function read(f: (uintptr) -> boolean) -> Error
    function write(f: (uintptr) -> boolean) -> Error
}

// Conn is implemented by some types in the net and os packages to provide
// access to the underlying file descriptor or handle.
export interface Conn {
    function syscall_conn() -> (RawConn, Error)
}
