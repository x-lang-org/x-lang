// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/syscall/unix/siginfo_linux.go
module unix

import syscall

const IS64BIT = ~(0 as uint) >> 63

// SiginfoChild is a struct filled in by Linux waitid syscall.
// In C, siginfo_t contains a union with multiple members;
// this struct corresponds to one used when Signo is SIGCHLD.
// NOTE fields are exported to be used by TestSiginfoChildLayout.
export struct SiginfoChild {
    export signo: int32,
    export si_errno_code: SiErrnoCode,
    _pad0: [int32; IS64BIT],
    export pid: int32,
    export uid: uint32,
    export status: int32,
    _pad1: [byte; 128 - (6 + IS64BIT) * 4],
}

// Possible values for SiginfoChild.Code field.
const CLD_EXITED: int32 = 1

const CLD_KILLED = 2

const CLD_DUMPED = 3

const CLD_TRAPPED = 4

const CLD_STOPPED = 5

const CLD_CONTINUED = 6

// These are the same as in syscall/syscall_linux.go.
const CORE = 0x80

const STOPPED = 0x7f

const CONTINUED = 0xffff

// SiginfoChild.wait_status converts SiginfoChild, as filled in by the waitid syscall,
// to syscall.WaitStatus.
export function (s: &SiginfoChild).wait_status() -> syscall::WaitStatus {
    let mutable ws: syscall::WaitStatus = 0
    when s.si_errno_code.code is {
        CLD_EXITED => {
            ws = (s.status << 8) as syscall::WaitStatus
        }
        CLD_DUMPED => {
            ws = (s.status as syscall::WaitStatus) | CORE
        }
        CLD_KILLED => {
            ws = s.status as syscall::WaitStatus
        }
        CLD_TRAPPED | CLD_STOPPED => {
            ws = ((s.status << 8) as syscall::WaitStatus) | STOPPED
        }
        CLD_CONTINUED => {
            ws = CONTINUED
        }
    }
    return ws
}
