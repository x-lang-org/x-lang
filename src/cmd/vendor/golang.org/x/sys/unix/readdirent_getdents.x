// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build aix || dragonfly || freebsd || linux || netbsd || openbsd

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/sys/unix/readdirent_getdents.go
module unix

import unsafe as _

//go:linkname read_dirent golang.org/x/sys/unix.ReadDirent
// read_dirent reads directory entries from fd and writes them into buf.
export function read_dirent(fd: integer, buf: [byte]) -> (integer, Error) {
    return getdents(fd, buf)
}
