// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !mips && !mipsle && !mips64 && !mips64le && !s390x && !ppc64 && linux

// X 0.0.3 — src/runtime/os_linux_generic.x
module runtime

const SS_DISABLE = 2

const NSIG = 65

const SIG_BLOCK = 0

const SIG_UNBLOCK = 1

const SIG_SETMASK = 2

// It's hard to tease out exactly how big a Sigset is, but
// rt_sigprocmask crashes if we get it wrong, so if binaries
// are running, this is right.
type Sigset = [uint32; 2]

let mutable sigset_all = Sigset { ~(0 as uint32), ~(0 as uint32) }

//x:nosplit
//x:nowritebarrierrec
function sigaddset(mutable mask: &Sigset, i: integer) {
    (*mask)[(i - 1) / 32] |= 1 << (((i as uint32) - 1) & 31)
}

function sigdelset(mutable mask: &Sigset, i: integer) {
    (*mask)[(i - 1) / 32] &= ~(1 << (((i as uint32) - 1) & 31))
}

//x:nosplit
function sigfillset(mutable mask: &uint64) {
    *mask = ~(0 as uint64)
}
