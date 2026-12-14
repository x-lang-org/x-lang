// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build dragonfly || freebsd || linux || netbsd || openbsd || solaris

// Translated from go1.27.5 src/os/pipe2_unix.go
module os

import syscall
import unsafe as _

//go:linkname pipe os.Pipe
// pipe returns a connected pair of Files; reads from r return bytes written to w.
// It returns the files and an error, if any.
export function pipe() -> (&File, &File, Error) {
    let p: [integer; 2] = ([integer; 2])::zero()
    let e = syscall::pipe2(p[0..], syscall::O_CLOEXEC)
    if e != nil {
        return (nil, nil, new_syscall_error("pipe2", e))
    }
    return (new_file_inner(p[0], "|0", KIND_PIPE, false), new_file_inner(p[1], "|1", KIND_PIPE, false), nil)
}
