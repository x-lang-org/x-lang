// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build darwin || zos

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/sys/unix/readdirent_getdirentries.go
module unix

import unsafe

//go:linkname read_dirent golang.org/x/sys/unix.ReadDirent
// read_dirent reads directory entries from fd and writes them into buf.
export function read_dirent(fd: integer, buf: [byte]) -> (integer, Error) {
    let base = (&uint64::zero()) as unsafe::Pointer as &uintptr
    return getdirentries(fd, buf, base)
}
