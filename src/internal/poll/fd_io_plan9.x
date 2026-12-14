// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/poll/fd_io_plan9.go
module poll

import internal.strconv
import runtime
import sync
import syscall
import unsafe as _

// AsyncIO implements asynchronous cancelable I/O.
// An asyncIO represents a single asynchronous Read or Write
// operation. The result is returned on the result channel.
// The undergoing I/O system call can either complete or be
// interrupted by a note.
struct AsyncIO {
    res: Channel<Result>,
    mu: sync::Mutex,
    pid: integer,
}

// Result is the return value of a Read or Write operation.
struct Result {
    n: integer,
    err: Error,
}

//go:linkname new_async_io internal/poll.newAsyncIO
// new_async_io returns a new asyncIO that performs an I/O
// operation by calling fn, which must do one and only one
// interruptible system call.
function new_async_io(fn: ([byte]) -> (integer, Error), b: [byte]) -> &AsyncIO {
    let mutable aio = &AsyncIO { res: Channel<Result>::new(0) }
    aio.mu.lock()
    concurrently { function() {
        runtime::lock_os_thread()
        runtime_ignore_hangup()
        aio.pid = syscall::getpid()
        aio.mu.unlock()
        let (n, err) = fn(b)
        aio.mu.lock()
        aio.pid = -1
        runtime_unignore_hangup()
        aio.mu.unlock()
        aio.res.send(Result { n: n, err: err })
    }() }
    return aio
}

// AsyncIO.cancel interrupts the I/O operation, causing
// the Wait function to return.
export function (mutable aio: &AsyncIO).cancel() {
    aio.mu.lock()
    defer aio.mu.unlock()
    if aio.pid == -1 {
        return
    }
    let (f, e) = syscall::open("/proc/" + strconv::itoa(aio.pid) + "/note", syscall::O_WRONLY)
    if e != nil {
        return
    }
    syscall::write(f, "hangup" as [byte])
    syscall::close(f)
}

// AsyncIO.wait for the I/O operation to complete.
export function (aio: &AsyncIO).wait() -> (integer, Error) {
    let res = aio.res.receive()
    return (res.n, res.err)
}

//go:linkname runtime_ignore_hangup internal/poll.runtime_ignoreHangup
// The following functions, provided by the runtime, are used to
// ignore and unignore the "hangup" signal received by the process.
extern function runtime_ignore_hangup()

//go:linkname runtime_unignore_hangup internal/poll.runtime_unignoreHangup
extern function runtime_unignore_hangup()
