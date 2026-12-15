// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build linux && (mips64 || mips64le)

// X 0.0.2 — src/runtime/os_linux_mips64x.x
module runtime

import internal.cpu

function archauxv(tag: uintptr, val: uintptr) {
    when tag is {
        AT_HWCAP => {
            cpu::hw_cap = val as uint
        }
    }
}

//x:nosplit
function cputicks_inner() -> int64 {
    return nanotime_inner()
}

const SS_DISABLE = 2

const NSIG = 129

const SIG_BLOCK = 1

const SIG_UNBLOCK = 2

const SIG_SETMASK = 3

type Sigset = [uint64; 2]

let mutable sigset_all = Sigset { ~(0 as uint64), ~(0 as uint64) }

//x:nosplit
//x:nowritebarrierrec
function sigaddset(mutable mask: &Sigset, i: integer) {
    (*mask)[(i - 1) / 64] |= 1 << (((i as uint32) - 1) & 63)
}

function sigdelset(mutable mask: &Sigset, i: integer) {
    (*mask)[(i - 1) / 64] &= ~(1 << (((i as uint32) - 1) & 63))
}

//x:nosplit
function sigfillset(mutable mask: &[uint64; 2]) {
    ((*mask)[0], (*mask)[1]) = (~(0 as uint64), ~(0 as uint64))
}
