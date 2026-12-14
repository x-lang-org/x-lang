// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build js && wasm

// Translated from go1.27.5 src/internal/syscall/unix/nonblocking_js.go
module unix

import unsafe as _

//go:linkname is_nonblock internal/syscall/unix.IsNonblock
export function is_nonblock(fd: integer) -> (boolean, Error) {
    return (false, nil)
}

//go:linkname has_nonblock_flag internal/syscall/unix.HasNonblockFlag
export function has_nonblock_flag(flag: integer) -> boolean {
    return false
}
