// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix || (js && wasm)

// Translated from go1.27.5 src/os/file_open_unix.go
module os

import internal.poll
import syscall
import unsafe as _

//go:linkname open_inner os.open
function open_inner(path: string, flag: integer, perm: uint32) -> (integer, poll::SysFile, Error) {
    let (fd, err) = syscall::open(path, flag, perm)
    return (fd, poll::SysFile {}, err)
}
