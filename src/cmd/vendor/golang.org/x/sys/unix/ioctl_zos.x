// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build zos && s390x

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/sys/unix/ioctl_zos.go
module unix

import runtime
import unsafe

// ioctl_set_int performs an ioctl operation which sets an integer value
// on fd, using the specified request number.
export function ioctl_set_int(fd: integer, req: integer, value: integer) -> Error {
    return ioctl(fd, req, value as uintptr)
}

// ioctl_set_winsize performs an ioctl on fd with a *Winsize argument.
// To change fd's window size, the req argument should be TIOCSWINSZ.
export function ioctl_set_winsize(fd: integer, req: integer, value: &Winsize) -> Error {
    return ioctl_ptr(fd, req, value as unsafe::Pointer)
}

// ioctl_set_termios performs an ioctl on fd with a *Termios.
// The req value is expected to be TCSETS, TCSETSW, or TCSETSF
export function ioctl_set_termios(fd: integer, req: integer, value: &Termios) -> Error {
    if req != tcsets and req != tcsetsw and req != tcsetsf {
        return enosys
    }
    let err = tcsetattr(fd, req as integer, value)
    runtime::keep_alive(value)
    return err
}

// ioctl_get_int performs an ioctl operation which gets an integer value
// from fd, using the specified request number.
// A few ioctl requests use the return value as an output parameter;
// for those, IoctlRetInt should be used instead of this function.
export function ioctl_get_int(fd: integer, req: integer) -> (integer, Error) {
    let mutable value: integer = 0
    let err = ioctl_ptr(fd, req, (&value) as unsafe::Pointer)
    return (value, err)
}

export function ioctl_get_winsize(fd: integer, req: integer) -> (&Winsize, Error) {
    let mutable value: Winsize = any::zero()
    let err = ioctl_ptr(fd, req, (&value) as unsafe::Pointer)
    return (&value, err)
}

// ioctl_get_termios performs an ioctl on fd with a *Termios.
// The req value is expected to be TCGETS
export function ioctl_get_termios(fd: integer, req: integer) -> (&Termios, Error) {
    let mutable value: Termios = any::zero()
    if req != tcgets {
        return (&value, enosys)
    }
    let err = tcgetattr(fd, &value)
    return (&value, err)
}
