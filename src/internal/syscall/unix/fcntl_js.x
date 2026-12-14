// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build js && wasm

// X 0.0.1 — src/internal/syscall/unix/fcntl_js.x
module unix

import syscall
import unsafe as _

//x:linkname fcntl internal/syscall/unix.Fcntl
export function fcntl(fd: integer, cmd: integer, arg: integer) -> (integer, Error) {
    return (0, syscall::ENOSYS)
}
