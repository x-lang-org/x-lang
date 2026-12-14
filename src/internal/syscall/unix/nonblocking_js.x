// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build js && wasm

// Translated from go1.27.5 src/internal/syscall/unix/nonblocking_js.go
module unix

export function is_nonblock(fd: integer) -> (boolean, Error) {
    return (false, nil)
}

export function has_nonblock_flag(flag: integer) -> boolean {
    return false
}
