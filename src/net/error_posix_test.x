// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !plan9

// Translated from go1.27.5 src/net/error_posix_test.go
module net

import os
import syscall
import testing

export function test_spurious_enotavail(mutable t: &testing::T) {
    for tt in [
        struct { error: Error, ok: boolean } { error: syscall::EADDRNOTAVAIL, ok: true },
        struct { error: Error, ok: boolean } { error: &os::SyscallError { syscall: "syscall", err: syscall::EADDRNOTAVAIL }, ok: true },
        struct { error: Error, ok: boolean } { error: &OpError { op: "op", err: syscall::EADDRNOTAVAIL }, ok: true },
        struct { error: Error, ok: boolean } { error: &OpError { op: "op", err: &os::SyscallError { syscall: "syscall", err: syscall::EADDRNOTAVAIL } }, ok: true },
        struct { error: Error, ok: boolean } { error: syscall::EINVAL, ok: false },
        struct { error: Error, ok: boolean } { error: &os::SyscallError { syscall: "syscall", err: syscall::EINVAL }, ok: false },
        struct { error: Error, ok: boolean } { error: &OpError { op: "op", err: syscall::EINVAL }, ok: false },
        struct { error: Error, ok: boolean } { error: &OpError { op: "op", err: &os::SyscallError { syscall: "syscall", err: syscall::EINVAL } }, ok: false }
    ] {
        {
            let ok = spurious_enotavail(tt.error)
            if ok != tt.ok {
                t.common.errorf("spuriousENOTAVAIL(%v) = %v; want %v", tt.error, ok, tt.ok)
            }
        }
    }
}
