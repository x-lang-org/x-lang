// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build aix || darwin || dragonfly || freebsd || linux || netbsd || openbsd || solaris || zos

// X 0.0.2 — src/cmd/vendor/golang.org/x/sys/unix/timestruct.x
module unix

import time as time_pkg
import unsafe as _

//x:linkname timespec_to_nsec cmd/vendor/golang.org/x/sys/unix.TimespecToNsec
// timespec_to_nsec returns the time stored in ts as nanoseconds.
export function timespec_to_nsec(mutable ts: Timespec) -> int64 {
    return ts.nano()
}

//x:linkname nsec_to_timespec cmd/vendor/golang.org/x/sys/unix.NsecToTimespec
// nsec_to_timespec converts a number of nanoseconds into a Timespec.
export function nsec_to_timespec(mutable nsec: int64) -> Timespec {
    let mutable sec = nsec / 1e9
    nsec = nsec % 1e9
    if nsec < 0 {
        nsec += 1e9
        sec -= 1
    }
    return set_timespec(sec, nsec)
}

//x:linkname time_to_timespec cmd/vendor/golang.org/x/sys/unix.TimeToTimespec
// time_to_timespec converts t into a Timespec.
// On some 32-bit systems the range of valid Timespec values are smaller
// than that of time.Time values.  So if t is out of the valid range of
// Timespec, it returns a zero Timespec and ERANGE.
export function time_to_timespec(t: time_pkg::Time) -> (Timespec, Error) {
    let sec = t.unix()
    let nsec = t.nanosecond() as int64
    let ts = set_timespec(sec, nsec)
    if ts.sec as int64 != sec {
        return (Timespec {}, ERANGE)
    }
    return (ts, nil)
}

//x:linkname timeval_to_nsec cmd/vendor/golang.org/x/sys/unix.TimevalToNsec
// timeval_to_nsec returns the time stored in tv as nanoseconds.
export function timeval_to_nsec(mutable tv: Timeval) -> int64 {
    return tv.nano()
}

//x:linkname nsec_to_timeval cmd/vendor/golang.org/x/sys/unix.NsecToTimeval
// nsec_to_timeval converts a number of nanoseconds into a Timeval.
export function nsec_to_timeval(mutable nsec: int64) -> Timeval {
    nsec += 999
    let mutable usec = nsec % 1e9 / 1e3
    let mutable sec = nsec / 1e9
    if usec < 0 {
        usec += 1e6
        sec -= 1
    }
    return set_timeval(sec, usec)
}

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
