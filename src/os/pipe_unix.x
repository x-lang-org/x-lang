// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build aix || darwin

// Translated from go1.27.5 src/os/pipe_unix.go
module os

import syscall
import unsafe as _

//go:linkname pipe os.Pipe
// pipe returns a connected pair of Files; reads from r return bytes written to w.
// It returns the files and an error, if any.
export function pipe() -> (&File, &File, Error) {
    let p: [integer; 2] = ([integer; 2])::zero()
    syscall::fork_lock.r_lock()
    let e = syscall::pipe(p[0..])
    if e != nil {
        syscall::fork_lock.r_unlock()
        return (nil, nil, new_syscall_error("pipe", e))
    }
    syscall::close_on_exec(p[0])
    syscall::close_on_exec(p[1])
    syscall::fork_lock.r_unlock()
    return (new_file_inner(p[0], "|0", KIND_PIPE, false), new_file_inner(p[1], "|1", KIND_PIPE, false), nil)
}
