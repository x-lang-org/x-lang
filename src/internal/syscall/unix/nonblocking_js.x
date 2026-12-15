// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build js && wasm

// X 0.0.2 — src/internal/syscall/unix/nonblocking_js.x
module unix

import unsafe as _

//x:linkname is_nonblock internal/syscall/unix.IsNonblock
export function is_nonblock(fd: integer) -> (boolean, Error) {
    return (false, nil)
}

//x:linkname has_nonblock_flag internal/syscall/unix.HasNonblockFlag
export function has_nonblock_flag(flag: integer) -> boolean {
    return false
}
