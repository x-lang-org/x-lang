// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package poll supports non-blocking I/O on file descriptors with polling.
// This supports I/O operations that block only a goroutine, not a thread.
// This is used by the net and os packages.
// It uses a poller built into the runtime, with support from the
// runtime scheduler.

// X 0.0.3 — src/internal/poll/fd.x
module poll

import errors
import unsafe as _

// ErrNetClosing is the type of the variable ErrNetClosing.
// This is used to implement the net.Error interface.
struct ErrNetClosing {}

// ErrNetClosing.error returns the error message for ErrNetClosing.
// Keep this string consistent because of issue #4373:
// since historically programs have not been able to detect
// this error, they look for the string.
export function (e: ErrNetClosing).error() -> string {
    return "use of closed network connection"
}

export function (e: ErrNetClosing).timeout() -> boolean {
    return false
}

export function (e: ErrNetClosing).temporary() -> boolean {
    return false
}

//x:linkname err_net_closing internal/poll.ErrNetClosing
// err_net_closing is returned when a network descriptor is used after
// it has been closed.
export let err_net_closing = ErrNetClosing {}

//x:linkname err_file_closing internal/poll.ErrFileClosing
// err_file_closing is returned when a file descriptor is used after it
// has been closed.
export let err_file_closing = errors::new("use of closed file")

//x:linkname err_no_deadline internal/poll.ErrNoDeadline
// err_no_deadline is returned when a request is made to set a deadline
// on a file type that does not use the poller.
export let err_no_deadline = errors::new("file type does not support deadline")

//x:linkname err_closing internal/poll.errClosing
// Return the appropriate closing error based on isFile.
function err_closing(is_file: boolean) -> Error {
    if is_file {
        return err_file_closing
    }
    return err_net_closing
}

//x:linkname err_deadline_exceeded internal/poll.ErrDeadlineExceeded
// err_deadline_exceeded is returned for an expired deadline.
// This is exported by the os package as os.ErrDeadlineExceeded.
export let err_deadline_exceeded: Error = &DeadlineExceededError {}

// DeadlineExceededError is returned for an expired deadline.
export struct DeadlineExceededError {}

// Implement the net.Error interface.
// The string is "i/o timeout" because that is what was returned
// by earlier Go versions. Changing it may break programs that
// match on error strings.
export function (e: &DeadlineExceededError).error() -> string {
    return "i/o timeout"
}

export function (e: &DeadlineExceededError).timeout() -> boolean {
    return true
}

export function (e: &DeadlineExceededError).temporary() -> boolean {
    return true
}

//x:linkname err_not_pollable internal/poll.ErrNotPollable
// err_not_pollable is returned when the file or socket is not suitable
// for event notification.
export let err_not_pollable = errors::new("not pollable")

//x:linkname consume_inner internal/poll.consume
// consume_inner removes data from a slice of byte slices, for writev.
function consume_inner(mutable v: &[[byte]], mutable n: int64) {
    while (*v).length() > 0 {
        let ln0 = (*v)[0].length() as int64
        if ln0 > n {
            (*v)[0] = (*v)[0][n..]
            return
        }
        n -= ln0
        (*v)[0] = nil
        *v = (*v)[1..]
    }
}

//x:linkname test_hook_did_writev internal/poll.TestHookDidWritev
// test_hook_did_writev is a hook for testing writev.
export let test_hook_did_writev = function(wrote: integer) {
}

// StringValue is an internal string definition for methods/functions
// that is not intended for use outside the standard libraries.
// Other packages in std that import internal/poll and have some
// exported APIs (now we've got some in net.rawConn) which are only used
// internally and are not intended to be used outside the standard libraries,
// Therefore, we make those APIs use internal types like poll.FD or poll.String
// in their function signatures to disable the usability of these APIs from
// external codebase.
export type StringValue = string
