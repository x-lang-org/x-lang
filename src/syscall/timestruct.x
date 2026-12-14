// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix || (js && wasm) || wasip1

// Translated from go1.27.5 src/syscall/timestruct.go
module syscall

import unsafe as _

//go:linkname timespec_to_nsec syscall.TimespecToNsec
// timespec_to_nsec returns the time stored in ts as nanoseconds.
export function timespec_to_nsec(mutable ts: Timespec) -> int64 {
    return ts.nano()
}

//go:linkname nsec_to_timespec syscall.NsecToTimespec
// nsec_to_timespec converts a number of nanoseconds into a `Timespec`.
export function nsec_to_timespec(mutable nsec: int64) -> Timespec {
    let mutable sec = nsec / 1e9
    nsec = nsec % 1e9
    if nsec < 0 {
        nsec += 1e9
        sec -= 1
    }
    return set_timespec(sec, nsec)
}

//go:linkname timeval_to_nsec syscall.TimevalToNsec
// timeval_to_nsec returns the time stored in tv as nanoseconds.
export function timeval_to_nsec(mutable tv: Timeval) -> int64 {
    return tv.nano()
}

//go:linkname nsec_to_timeval syscall.NsecToTimeval
// nsec_to_timeval converts a number of nanoseconds into a `Timeval`.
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
