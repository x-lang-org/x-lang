// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build dragonfly || freebsd || linux || netbsd || openbsd || solaris

// Translated from go1.27.5 src/syscall/forkpipe2.go
module syscall

import sync

// fork_exec_pipe atomically opens a pipe with O_CLOEXEC set on both file
// descriptors.
function fork_exec_pipe(p: [integer]) -> Error {
    return pipe2(p, O_CLOEXEC)
}

// Guard the forking variable.
let mutable forking_lock = sync::Mutex {}

// Number of tasks currently forking, and thus the
// number of tasks holding a conceptual write lock
// on ForkLock.
let mutable forking: integer = 0

// has_waiting_readers reports whether any task is waiting
// to acquire a read lock on rw. It is defined in the sync package.
extern function has_waiting_readers(rw: &sync::RWMutex) -> boolean

// acquire_fork_lock acquires a write lock on ForkLock.
// ForkLock is exported and we've promised that during a fork
// we will call ForkLock.Lock, so that no other threads create
// new fds that are not yet close-on-exec before we fork.
// But that forces all fork calls to be serialized, which is bad.
// But we haven't promised that serialization, and it is essentially
// undetectable by other users of ForkLock, which is good.
// Avoid the serialization by ensuring that ForkLock is locked
// at the first fork and unlocked when there are no more forks.
function acquire_fork_lock() {
    forking_lock.lock()
    defer forking_lock.unlock()
    if forking == 0 {
        fork_lock.lock()
        forking += 1
        return
    }
    if has_waiting_readers(&fork_lock) {
        forking_lock.unlock()
        fork_lock.r_lock()
        fork_lock.r_unlock()
        forking_lock.lock()
        if forking == 0 {
            fork_lock.lock()
        }
    }
    forking += 1
}

// release_fork_lock releases the conceptual write lock on ForkLock
// acquired by acquireForkLock.
function release_fork_lock() {
    forking_lock.lock()
    defer forking_lock.unlock()
    if forking <= 0 {
        panic("syscall.releaseForkLock: negative count")
    }
    forking -= 1
    if forking == 0 {
        fork_lock.unlock()
    }
}
