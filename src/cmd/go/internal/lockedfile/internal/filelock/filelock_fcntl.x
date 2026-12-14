// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build aix || (solaris && !illumos)
// This code implements the filelock API using POSIX 'fcntl' locks, which attach
// to an (inode, process) pair rather than a file descriptor. To avoid unlocking
// files prematurely when the same file is opened through different descriptors,
// we allow only one read-lock at a time.
//
// Most platforms provide some alternative API, such as an 'flock' system call
// or an F_OFD_SETLK command for 'fcntl', that allows for better concurrency and
// does not require per-inode bookkeeping in the application.

// Translated from go1.27.5 src/cmd/go/internal/lockedfile/internal/filelock/filelock_fcntl.go
module filelock

import errors
import io
import io.fs
import math.rand
import sync
import syscall
import time

type LockType = int16

const READ_LOCK: LockType = syscall::F_RDLCK

const WRITE_LOCK: LockType = syscall::F_WRLCK

alias Inode = uint64

struct InodeLock {
    owner: File,
    queue: [Channel<File>],
}

let mutable mu: sync::Mutex

let mutable inodes = ({File: Inode})::new()

let mutable locks = ({Inode: InodeLock})::new()

function lock_inner(f: File, lt: LockType) -> Error {
    let mutable err: Error = nil
    let mutable fi: fs::FileInfo = nil
    (fi, err) = f.stat()
    if err != nil {
        return err
    }
    let ino = (assert_as<&syscall::Stat_t>(fi.sys())).ino
    mu.lock()
    {
        let (i, dup) = inodes[f]
        if dup and i != ino {
            mu.unlock()
            return &fs::PathError { op: lt.string(), path: f.name(), err: errors::new("inode for file changed since last Lock or RLock") }
        }
    }
    inodes[f] = ino
    let mutable wait: Channel<File> = nil
    let mutable l = locks[ino]
    if l.owner == f {
    } else if l.owner == nil {
        l.owner = f
    } else {
        wait = Channel<File>::new()
        l.queue = l.queue.appending(wait)
    }
    locks[ino] = l
    mu.unlock()
    if wait != nil {
        wait.send(f)
    }
    let mutable next_sleep = 1 * time::MILLISECOND
    const MAX_SLEEP = 500 * time::MILLISECOND
    loop {
        err = setlkw(f.fd(), lt)
        if err != syscall::EDEADLK {
            break
        }
        time::sleep(next_sleep)
        next_sleep += next_sleep
        if next_sleep > MAX_SLEEP {
            next_sleep = MAX_SLEEP
        }
        next_sleep += ((0.1 * rand::float64_val() - 0.05) * (next_sleep as float)) as time::Duration
    }
    if err != nil {
        unlock_inner(f)
        return &fs::PathError { op: lt.string(), path: f.name(), err: err }
    }
    return nil
}

function unlock_inner(f: File) -> Error {
    let mutable owner: File = nil
    mu.lock()
    let (ino, ok) = inodes[f]
    if ok {
        owner = locks[ino].owner
    }
    mu.unlock()
    if owner != f {
        panic("unlock called on a file that is not locked")
    }
    let err = setlkw(f.fd(), syscall::F_UNLCK)
    mu.lock()
    let mutable l = locks[ino]
    if l.queue.length() == 0 {
        locks.remove(ino)
    } else {
        l.owner = l.queue[0].receive()
        l.queue = l.queue[1..]
        locks[ino] = l
    }
    inodes.remove(f)
    mu.unlock()
    return err
}

// setlkw calls FcntlFlock with F_SETLKW for the entire file indicated by fd.
function setlkw(fd: uintptr, lt: LockType) -> Error {
    loop {
        let err = syscall::fcntl_flock(fd, syscall::F_SETLKW, &syscall::Flock_t { type: lt as int16, whence: io::SEEK_START, start: 0, len: 0 })
        if err != syscall::EINTR {
            return err
        }
    }
}
