// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package syscall contains an interface to the low-level operating system
// primitives. The details vary depending on the underlying system, and
// by default, godoc will display the syscall documentation for the current
// system. If you want godoc to display syscall documentation for another
// system, set $GOOS and $GOARCH to the desired system. For example, if
// you want to view documentation for freebsd/arm on linux/amd64, set $GOOS
// to freebsd and $GOARCH to arm.
// The primary use of syscall is inside other packages that provide a more
// portable interface to the system, such as "os", "time" and "net".  Use
// those packages rather than this one if you can.
// For details of the functions and data types in this package consult
// the manuals for the appropriate operating system.
// These calls return err == nil to indicate success; otherwise
// err is an operating system error describing the failure.
// On most systems, that error has type [Errno].
//
// NOTE: Most of the functions, types, and constants defined in
// this package are also available in the [golang.org/x/sys] package.
// That package has more system call support than this one,
// and most new code should prefer that package where possible.
// See https://golang.org/s/go1.4-syscall for more information.

// Translated from go1.27.5 src/syscall/syscall.go
module syscall

import internal.bytealg
import unsafe as _

//go:linkname string_byte_slice syscall.StringByteSlice
// string_byte_slice converts a string to a NUL-terminated [byte],
// If s contains a NUL byte this function panics instead of
// returning an error.
// Deprecated: Use ByteSliceFromString instead.
export function string_byte_slice(s: string) -> [byte] {
    let (a, err) = byte_slice_from_string(s)
    if err != nil {
        panic("syscall: string with NUL passed to StringByteSlice")
    }
    return a
}

//go:linkname byte_slice_from_string syscall.ByteSliceFromString
// byte_slice_from_string returns a NUL-terminated slice of bytes
// containing the text of s. If s contains a NUL byte at any
// location, it returns (nil, `EINVAL`).
export function byte_slice_from_string(s: string) -> ([byte], Error) {
    if bytealg::index_byte_string(s, 0) != -1 {
        return (nil, EINVAL)
    }
    let a = ([byte])::with_length(s.length() + 1)
    a.copy_from(s)
    return (a, nil)
}

//go:linkname string_byte_ptr syscall.StringBytePtr
// string_byte_ptr returns a pointer to a NUL-terminated array of bytes.
// If s contains a NUL byte this function panics instead of returning
// an error.
// Deprecated: Use `byte_ptr_from_string` instead.
export function string_byte_ptr(s: string) -> &byte {
    return &string_byte_slice(s)[0]
}

//go:linkname byte_ptr_from_string syscall.BytePtrFromString
// byte_ptr_from_string returns a pointer to a NUL-terminated array of
// bytes containing the text of s. If s contains a NUL byte at any
// location, it returns (nil, `EINVAL`).
export function byte_ptr_from_string(s: string) -> (&byte, Error) {
    let (mutable a, err) = byte_slice_from_string(s)
    if err != nil {
        return (nil, err)
    }
    return (&a[0], nil)
}

//go:linkname zero syscall._zero
// Single-word zero for use when we need a valid pointer to 0 bytes.
// See mksyscall.pl.
let mutable zero: uintptr

// Timespec.unix returns the time stored in ts as seconds plus nanoseconds.
export function (ts: &Timespec).unix() -> (int64, int64) {
    return (ts.sec as int64, ts.nsec as int64)
}

// Timeval.unix returns the time stored in tv as seconds plus nanoseconds.
export function (tv: &Timeval).unix() -> (int64, int64) {
    return (tv.sec as int64, (tv.usec as int64) * 1000)
}

// Timespec.nano returns the time stored in ts as nanoseconds.
export function (ts: &Timespec).nano() -> int64 {
    return (ts.sec as int64) * 1e9 + (ts.nsec as int64)
}

// Timeval.nano returns the time stored in tv as nanoseconds.
export function (tv: &Timeval).nano() -> int64 {
    return (tv.sec as int64) * 1e9 + (tv.usec as int64) * 1000
}

//go:linkname getpagesize syscall.Getpagesize
export extern function getpagesize() -> integer

//go:linkname exit syscall.Exit
export extern function exit(code: integer)

//go:linkname runtime_setenv syscall.runtimeSetenv
// runtime_setenv and runtimeUnsetenv are provided by the runtime.
extern function runtime_setenv(k: string, v: string)

//go:linkname runtime_unsetenv syscall.runtimeUnsetenv
extern function runtime_unsetenv(k: string)

//go:linkname runtime_clearenv syscall.runtimeClearenv
// runtime_clearenv is provided by the runtime (on platforms without
// clearenv(3), it is just a wrapper around runtimeUnsetenv).
extern function runtime_clearenv(env: {string: integer})
