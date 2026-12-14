// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// The standard Linux sigset type on big-endian 64-bit machines.
//go:build linux && (ppc64 || s390x)

// Translated from go1.27.5 src/runtime/os_linux_be64.go
module runtime

const SS_DISABLE = 2

const NSIG = 65

const SIG_BLOCK = 0

const SIG_UNBLOCK = 1

const SIG_SETMASK = 2

type Sigset = uint64

let mutable sigset_all = (~(0 as uint64)) as Sigset

//go:nosplit
//go:nowritebarrierrec
function sigaddset(mutable mask: &Sigset, i: integer) {
    if i > 64 {
        throw("unexpected signal greater than 64")
    }
    *mask |= 1 << ((i as uint) - 1)
}

function sigdelset(mutable mask: &Sigset, i: integer) {
    if i > 64 {
        throw("unexpected signal greater than 64")
    }
    *mask &= ~(1 << ((i as uint) - 1))
}

//go:nosplit
function sigfillset(mutable mask: &uint64) {
    *mask = ~(0 as uint64)
}
