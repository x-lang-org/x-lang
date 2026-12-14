// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build js && wasm

// Translated from go1.27.5 src/internal/syscall/unix/fcntl_js.go
module unix

import syscall
import unsafe as _

//go:linkname fcntl internal/syscall/unix.Fcntl
export function fcntl(fd: integer, cmd: integer, arg: integer) -> (integer, Error) {
    return (0, syscall::ENOSYS)
}
