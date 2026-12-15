// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build darwin || dragonfly || freebsd || hurd || linux || netbsd || openbsd

// X 0.0.1 — src/cmd/vendor/golang.org/x/sys/unix/ioctl_unsigned.x
module unix

import unsafe

//x:linkname ioctl_set_int cmd/vendor/golang.org/x/sys/unix.IoctlSetInt
// ioctl_set_int performs an ioctl operation which sets an integer value
// on fd, using the specified request number.
export function ioctl_set_int(fd: integer, req: uint, value: integer) -> Error {
    return ioctl(fd, req, value as uintptr)
}

//x:linkname ioctl_set_pointer_int cmd/vendor/golang.org/x/sys/unix.IoctlSetPointerInt
// ioctl_set_pointer_int performs an ioctl operation which sets an
// integer value on fd, using the specified request number. The ioctl
// argument is called with a pointer to the integer value, rather than
// passing the integer value directly.
export function ioctl_set_pointer_int(fd: integer, req: uint, value: integer) -> Error {
    let mutable v = value as int32
    return ioctl_ptr(fd, req, (&v) as unsafe::Pointer)
}

//x:linkname ioctl_set_string cmd/vendor/golang.org/x/sys/unix.IoctlSetString
// ioctl_set_string performs an ioctl operation which sets a string value
// on fd, using the specified request number.
export function ioctl_set_string(fd: integer, req: uint, value: string) -> Error {
    let mutable bs = (value as [byte]).appending(0)
    return ioctl_ptr(fd, req, (&bs[0]) as unsafe::Pointer)
}

//x:linkname ioctl_set_winsize cmd/vendor/golang.org/x/sys/unix.IoctlSetWinsize
// ioctl_set_winsize performs an ioctl on fd with a *Winsize argument.
// To change fd's window size, the req argument should be TIOCSWINSZ.
export function ioctl_set_winsize(fd: integer, req: uint, value: &Winsize) -> Error {
    return ioctl_ptr(fd, req, value as unsafe::Pointer)
}

//x:linkname ioctl_set_termios cmd/vendor/golang.org/x/sys/unix.IoctlSetTermios
// ioctl_set_termios performs an ioctl on fd with a *Termios.
// The req value will usually be TCSETA or TIOCSETA.
export function ioctl_set_termios(fd: integer, req: uint, value: &Termios) -> Error {
    return ioctl_ptr(fd, req, value as unsafe::Pointer)
}

//x:linkname ioctl_get_int cmd/vendor/golang.org/x/sys/unix.IoctlGetInt
// ioctl_get_int performs an ioctl operation which gets an integer value
// from fd, using the specified request number.
// A few ioctl requests use the return value as an output parameter;
// for those, IoctlRetInt should be used instead of this function.
export function ioctl_get_int(fd: integer, req: uint) -> (integer, Error) {
    let mutable value: integer = 0
    let err = ioctl_ptr(fd, req, (&value) as unsafe::Pointer)
    return (value, err)
}

//x:linkname ioctl_get_winsize cmd/vendor/golang.org/x/sys/unix.IoctlGetWinsize
export function ioctl_get_winsize(fd: integer, req: uint) -> (&Winsize, Error) {
    let mutable value = Winsize {}
    let err = ioctl_ptr(fd, req, (&value) as unsafe::Pointer)
    return (&value, err)
}

//x:linkname ioctl_get_termios cmd/vendor/golang.org/x/sys/unix.IoctlGetTermios
export function ioctl_get_termios(fd: integer, req: uint) -> (&Termios, Error) {
    let mutable value = Termios {}
    let err = ioctl_ptr(fd, req, (&value) as unsafe::Pointer)
    return (&value, err)
}
