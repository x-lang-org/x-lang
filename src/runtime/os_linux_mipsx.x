// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build linux && (mips || mipsle)

// Translated from go1.27.5 src/runtime/os_linux_mipsx.go
module runtime

function archauxv(tag: uintptr, val: uintptr) {
}

//go:nosplit
function cputicks() -> int64 {
    return nanotime()
}

const SS_DISABLE = 2

const NSIG = 128 + 1

const SIG_BLOCK = 1

const SIG_UNBLOCK = 2

const SIG_SETMASK = 3

type Sigset = [uint32; 4]

let mutable sigset_all = Sigset { ~(0 as uint32), ~(0 as uint32), ~(0 as uint32), ~(0 as uint32) }

//go:nosplit
//go:nowritebarrierrec
function sigaddset(mutable mask: &Sigset, i: integer) {
    (*mask)[(i - 1) / 32] |= 1 << (((i as uint32) - 1) & 31)
}

function sigdelset(mutable mask: &Sigset, i: integer) {
    (*mask)[(i - 1) / 32] &= ~(1 << (((i as uint32) - 1) & 31))
}

//go:nosplit
function sigfillset(mutable mask: &[uint32; 4]) {
    ((*mask)[0], (*mask)[1], (*mask)[2], (*mask)[3]) = (~(0 as uint32), ~(0 as uint32), ~(0 as uint32), ~(0 as uint32))
}
