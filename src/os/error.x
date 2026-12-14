// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/os/error.go
module os

import internal.poll
import io.fs
import unsafe as _

//go:linkname err_invalid os.ErrInvalid
// err_invalid indicates an invalid argument.
// Methods on File will return this error when the receiver is nil.
export let err_invalid = fs::err_invalid

//go:linkname err_permission os.ErrPermission
export let err_permission = fs::err_permission

//go:linkname err_exist os.ErrExist
export let err_exist = fs::err_exist

//go:linkname err_not_exist os.ErrNotExist
export let err_not_exist = fs::err_not_exist

//go:linkname err_closed os.ErrClosed
export let err_closed = fs::err_closed

//go:linkname err_no_deadline os.ErrNoDeadline
export let err_no_deadline = err_no_deadline_inner()

//go:linkname err_deadline_exceeded os.ErrDeadlineExceeded
export let err_deadline_exceeded = err_deadline_exceeded_inner()

//go:linkname err_no_deadline_inner os.errNoDeadline
function err_no_deadline_inner() -> Error {
    return poll::err_no_deadline
}

//go:linkname err_deadline_exceeded_inner os.errDeadlineExceeded
// err_deadline_exceeded_inner returns the value for os.ErrDeadlineExceeded.
// This error comes from the internal/poll package, which is also
// used by package net. Doing it this way ensures that the net
// package will return os.ErrDeadlineExceeded for an exceeded deadline,
// as documented by net.Conn.SetDeadline, without requiring any extra
// work in the net package and without requiring the internal/poll
// package to import os (which it can't, because that would be circular).
function err_deadline_exceeded_inner() -> Error {
    return poll::err_deadline_exceeded
}

interface Timeout {
    function timeout() -> boolean
}

// PathError records an error and the operation and file path that caused it.
export alias PathError = fs::PathError

// SyscallError records an error from a specific system call.
export struct SyscallError {
    export syscall: string,
    export err: Error,
}

export function (e: &SyscallError).error() -> string {
    return e.syscall + ": " + e.err.error()
}

export function (e: &SyscallError).unwrap() -> Error {
    return e.err
}

// SyscallError.timeout reports whether this error represents a timeout.
export function (e: &SyscallError).timeout() -> boolean {
    let (t, ok) = try_as<Timeout>(e.err)
    return ok and t.timeout()
}

//go:linkname new_syscall_error os.NewSyscallError
// new_syscall_error returns, as an error, a new `SyscallError`
// with the given system call name and error details.
// As a convenience, if err is nil, NewSyscallError returns nil.
export function new_syscall_error(syscall: string, err: Error) -> Error {
    if err == nil {
        return nil
    }
    return &SyscallError { syscall: syscall, err: err }
}

//go:linkname is_exist os.IsExist
// is_exist returns a boolean indicating whether its argument is known to report
// that a file or directory already exists. It is satisfied by `err_exist` as
// well as some syscall errors.
// This function predates `errors::is`. It only supports errors returned by
// the os package. New code should use errors.Is(err, fs.ErrExist).
export function is_exist(err: Error) -> boolean {
    return underlying_error_is(err, err_exist)
}

//go:linkname is_not_exist os.IsNotExist
// is_not_exist returns a boolean indicating whether its argument is known to
// report that a file or directory does not exist. It is satisfied by
// `err_not_exist` as well as some syscall errors.
// This function predates `errors::is`. It only supports errors returned by
// the os package. New code should use errors.Is(err, fs.ErrNotExist).
export function is_not_exist(err: Error) -> boolean {
    return underlying_error_is(err, err_not_exist)
}

//go:linkname is_permission os.IsPermission
// is_permission returns a boolean indicating whether its argument is known to
// report that permission is denied. It is satisfied by `err_permission` as well
// as some syscall errors.
// This function predates `errors::is`. It only supports errors returned by
// the os package. New code should use errors.Is(err, fs.ErrPermission).
export function is_permission(err: Error) -> boolean {
    return underlying_error_is(err, err_permission)
}

//go:linkname is_timeout os.IsTimeout
// is_timeout returns a boolean indicating whether its argument is known
// to report that a timeout occurred.
// This function predates `errors::is`, and the notion of whether an
// error indicates a timeout can be ambiguous. For example, the Unix
// error EWOULDBLOCK sometimes indicates a timeout and sometimes does not.
// New code should use errors.Is with a value appropriate to the call
// returning the error, such as [os.ErrDeadlineExceeded].
export function is_timeout(err: Error) -> boolean {
    let (terr, ok) = try_as<Timeout>(underlying_error(err))
    return ok and terr.timeout()
}

//go:linkname underlying_error_is os.underlyingErrorIs
function underlying_error_is(mutable err: Error, target: Error) -> boolean {
    err = underlying_error(err)
    if err == target {
        return true
    }
    let (e, ok) = try_as<SyscallErrorType>(err)
    return ok and e.is(target)
}

//go:linkname underlying_error os.underlyingError
// underlying_error returns the underlying error for known os error types.
function underlying_error(err: Error) -> Error {
    when err is {
        &PathError as err => {
            return err.err
        }
        &LinkError as err => {
            return err.err
        }
        &SyscallError as err => {
            return err.err
        }
    }
    return err
}
