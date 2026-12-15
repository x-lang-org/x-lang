// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build aix || darwin

// X 0.0.2 — src/syscall/forkpipe.x
module syscall

import unsafe as _

//x:linkname fork_exec_pipe syscall.forkExecPipe
// fork_exec_pipe opens a pipe and non-atomically sets O_CLOEXEC on both file
// descriptors.
function fork_exec_pipe(p: [integer]) -> Error {
    let mutable err = pipe(p)
    if err != nil {
        return err
    }
    (_, err) = fcntl(p[0], F_SETFD, FD_CLOEXEC)
    if err != nil {
        return err
    }
    (_, err) = fcntl(p[1], F_SETFD, FD_CLOEXEC)
    return err
}

//x:linkname acquire_fork_lock syscall.acquireForkLock
function acquire_fork_lock() {
    fork_lock.lock()
}

//x:linkname release_fork_lock syscall.releaseForkLock
function release_fork_lock() {
    fork_lock.unlock()
}
