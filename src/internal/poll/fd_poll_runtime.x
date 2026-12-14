// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix || windows || wasip1

// Translated from go1.27.5 src/internal/poll/fd_poll_runtime.go
module poll

import errors
import sync
import syscall
import time
import unsafe as _

// runtime_nano returns the current value of the runtime clock in nanoseconds.
//go:linkname runtime_nano runtime.nanotime
extern function runtime_nano() -> int64

//go:linkname runtime_poll_server_init internal/poll.runtime_pollServerInit
extern function runtime_poll_server_init()

//go:linkname runtime_poll_open internal/poll.runtime_pollOpen
extern function runtime_poll_open(fd: uintptr) -> (uintptr, integer)

//go:linkname runtime_poll_close internal/poll.runtime_pollClose
extern function runtime_poll_close(ctx: uintptr)

//go:linkname runtime_poll_wait internal/poll.runtime_pollWait
extern function runtime_poll_wait(ctx: uintptr, mode: integer) -> integer

//go:linkname runtime_poll_wait_canceled internal/poll.runtime_pollWaitCanceled
extern function runtime_poll_wait_canceled(ctx: uintptr, mode: integer)

//go:linkname runtime_poll_reset internal/poll.runtime_pollReset
extern function runtime_poll_reset(ctx: uintptr, mode: integer) -> integer

//go:linkname runtime_poll_set_deadline internal/poll.runtime_pollSetDeadline
extern function runtime_poll_set_deadline(ctx: uintptr, d: int64, mode: integer)

//go:linkname runtime_poll_unblock internal/poll.runtime_pollUnblock
extern function runtime_poll_unblock(ctx: uintptr)

//go:linkname runtime_is_poll_server_descriptor internal/poll.runtime_isPollServerDescriptor
extern function runtime_is_poll_server_descriptor(fd: uintptr) -> boolean

struct PollDesc {
    runtime_ctx: uintptr,
}

//go:linkname server_init internal/poll.serverInit
let mutable server_init: sync::Once

function (mutable pd: &PollDesc).init(fd: &FD) -> Error {
    server_init.do(runtime_poll_server_init)
    let (ctx, errno) = runtime_poll_open(fd.sysfd as uintptr)
    if errno != 0 {
        return errno_err(errno as syscall::Errno)
    }
    pd.runtime_ctx = ctx
    return nil
}

function (mutable pd: &PollDesc).close() {
    if pd.runtime_ctx == 0 {
        return
    }
    runtime_poll_close(pd.runtime_ctx)
    pd.runtime_ctx = 0
}

// Evict evicts fd from the pending list, unblocking any I/O running on fd.
function (pd: &PollDesc).evict() {
    if pd.runtime_ctx == 0 {
        return
    }
    runtime_poll_unblock(pd.runtime_ctx)
}

function (pd: &PollDesc).prepare(mode: integer, is_file: boolean) -> Error {
    if pd.runtime_ctx == 0 {
        return nil
    }
    let res = runtime_poll_reset(pd.runtime_ctx, mode)
    return convert_err(res, is_file)
}

function (mutable pd: &PollDesc).prepare_read(is_file: boolean) -> Error {
    return pd.prepare('r', is_file)
}

function (mutable pd: &PollDesc).prepare_write(is_file: boolean) -> Error {
    return pd.prepare('w', is_file)
}

function (pd: &PollDesc).wait(mode: integer, is_file: boolean) -> Error {
    if pd.runtime_ctx == 0 {
        return errors::new("waiting for unsupported file type")
    }
    let res = runtime_poll_wait(pd.runtime_ctx, mode)
    return convert_err(res, is_file)
}

function (mutable pd: &PollDesc).wait_read(is_file: boolean) -> Error {
    return pd.wait('r', is_file)
}

function (mutable pd: &PollDesc).wait_write(is_file: boolean) -> Error {
    return pd.wait('w', is_file)
}

function (pd: &PollDesc).wait_canceled(mode: integer) {
    if pd.runtime_ctx == 0 {
        return
    }
    runtime_poll_wait_canceled(pd.runtime_ctx, mode)
}

function (pd: &PollDesc).pollable() -> boolean {
    return pd.runtime_ctx != 0
}

const POLL_NO_ERROR = 0

const POLL_ERR_CLOSING = 1

const POLL_ERR_TIMEOUT = 2

const POLL_ERR_NOT_POLLABLE = 3

//go:linkname convert_err internal/poll.convertErr
function convert_err(res: integer, is_file: boolean) -> Error {
    when res is {
        POLL_NO_ERROR => {
            return nil
        }
        POLL_ERR_CLOSING => {
            return err_closing(is_file)
        }
        POLL_ERR_TIMEOUT => {
            return err_deadline_exceeded
        }
        POLL_ERR_NOT_POLLABLE => {
            return err_not_pollable
        }
    }
    println("unreachable: ", res)
    panic("unreachable")
}

// FD.set_deadline sets the read and write deadlines associated with fd.
export function (fd: &FD).set_deadline(t: time::Time) -> Error {
    return set_deadline_impl(fd, t, 'r' + 'w')
}

// FD.set_read_deadline sets the read deadline associated with fd.
export function (fd: &FD).set_read_deadline(t: time::Time) -> Error {
    return set_deadline_impl(fd, t, 'r')
}

// FD.set_write_deadline sets the write deadline associated with fd.
export function (fd: &FD).set_write_deadline(t: time::Time) -> Error {
    return set_deadline_impl(fd, t, 'w')
}

//go:linkname set_deadline_impl internal/poll.setDeadlineImpl
function set_deadline_impl(mutable fd: &FD, t: time::Time, mode: integer) -> Error {
    let mutable d: int64 = 0
    if not t.is_zero() {
        d = time::until(t) as int64
        if d == 0 {
            d = -1
        }
    }
    {
        let err = fd.incref()
        if err != nil {
            return err
        }
    }
    defer fd.decref()
    if fd.pd.runtime_ctx == 0 {
        return err_no_deadline
    }
    runtime_poll_set_deadline(fd.pd.runtime_ctx, d, mode)
    return nil
}

// is_poll_descriptor reports whether fd is the descriptor being used by the poller.
// This is only used for testing.
// IsPollDescriptor should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/opencontainers/runc
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//go:linkname is_poll_descriptor internal/poll.IsPollDescriptor
export function is_poll_descriptor(fd: uintptr) -> boolean {
    return runtime_is_poll_server_descriptor(fd)
}
