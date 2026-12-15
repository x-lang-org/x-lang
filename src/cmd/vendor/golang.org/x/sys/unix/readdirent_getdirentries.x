// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build darwin || zos

// X 0.0.1 — src/cmd/vendor/golang.org/x/sys/unix/readdirent_getdirentries.x
module unix

import unsafe

//x:linkname read_dirent cmd/vendor/golang.org/x/sys/unix.ReadDirent
// read_dirent reads directory entries from fd and writes them into buf.
export function read_dirent(fd: integer, buf: [byte]) -> (integer, Error) {
    let base = (&uint64::zero()) as unsafe::Pointer as &uintptr
    return getdirentries(fd, buf, base)
}
