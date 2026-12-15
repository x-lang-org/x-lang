// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build aix || dragonfly || freebsd || linux || netbsd || openbsd

// X 0.0.1 — src/cmd/vendor/golang.org/x/sys/unix/readdirent_getdents.x
module unix

import unsafe as _

//x:linkname read_dirent cmd/vendor/golang.org/x/sys/unix.ReadDirent
// read_dirent reads directory entries from fd and writes them into buf.
export function read_dirent(fd: integer, buf: [byte]) -> (integer, Error) {
    return getdents(fd, buf)
}
