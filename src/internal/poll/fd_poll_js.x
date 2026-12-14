// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build js && wasm

// Translated from go1.27.5 src/internal/poll/fd_poll_js.go
module poll

import syscall
import time
import unsafe as _

struct PollDesc {
    fd: &FD,
    closing: boolean,
}

function (mutable pd: &PollDesc).init(fd: &FD) -> Error {
    pd.fd = fd
    return nil
}

function (pd: &PollDesc).close() {
}

function (mutable pd: &PollDesc).evict() {
    pd.closing = true
    if pd.fd != nil {
        syscall::stop_io(pd.fd.sysfd)
    }
}

function (pd: &PollDesc).prepare(mode: integer, is_file: boolean) -> Error {
    if pd.closing {
        return err_closing(is_file)
    }
    return nil
}

function (mutable pd: &PollDesc).prepare_read(is_file: boolean) -> Error {
    return pd.prepare('r', is_file)
}

function (mutable pd: &PollDesc).prepare_write(is_file: boolean) -> Error {
    return pd.prepare('w', is_file)
}

function (pd: &PollDesc).wait(mode: integer, is_file: boolean) -> Error {
    if pd.closing {
        return err_closing(is_file)
    }
    if is_file {
        return nil
    }
    return err_deadline_exceeded
}

function (mutable pd: &PollDesc).wait_read(is_file: boolean) -> Error {
    return pd.wait('r', is_file)
}

function (mutable pd: &PollDesc).wait_write(is_file: boolean) -> Error {
    return pd.wait('w', is_file)
}

function (pd: &PollDesc).wait_canceled(mode: integer) {
}

function (pd: &PollDesc).pollable() -> boolean {
    return true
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
    let mutable d = t.unix_nano()
    if t.is_zero() {
        d = 0
    }
    {
        let err = fd.incref()
        if err != nil {
            return err
        }
    }
    when mode is {
        'r' => {
            syscall::set_read_deadline(fd.sysfd, d)
        }
        'w' => {
            syscall::set_write_deadline(fd.sysfd, d)
        }
        'r' + 'w' => {
            syscall::set_read_deadline(fd.sysfd, d)
            syscall::set_write_deadline(fd.sysfd, d)
        }
    }
    fd.decref()
    return nil
}

//go:linkname is_poll_descriptor internal/poll.IsPollDescriptor
// is_poll_descriptor reports whether fd is the descriptor being used by the poller.
// This is only used for testing.
export function is_poll_descriptor(fd: uintptr) -> boolean {
    return false
}
