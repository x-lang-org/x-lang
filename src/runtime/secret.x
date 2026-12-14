// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build (amd64 || arm64) && linux

// Translated from go1.27.5 src/runtime/secret.go
module runtime

import internal.goarch
import unsafe

//go:linkname secret_count runtime/secret.count
function secret_count() -> int32 {
    return getg().secret
}

//go:linkname secret_inc runtime/secret.inc
function secret_inc() {
    let mutable gp = getg()
    gp.secret += 1
}

//go:linkname secret_dec runtime/secret.dec
function secret_dec() {
    let mutable gp = getg()
    gp.secret -= 1
}

//go:linkname secret_erase_secrets runtime/secret.eraseSecrets
function secret_erase_secrets() {
    let lo = getg().stack.lo
    systemstack(function() {
        let mp = acquirem()
        let mutable sp = mp.curg.sched.sp
        sp -= goarch::PTR_SIZE
        memclr_no_heap_pointers(lo as unsafe::Pointer, sp - lo)
        releasem(mp)
    })
}

//go:linkname add_secret runtime.addSecret
// add_secret records the fact that we need to zero p immediately
// when it is freed.
function add_secret(p: unsafe::Pointer, size: uintptr) {
    lock(&mheap_.speciallock)
    let mutable s = mheap_.special_secret_alloc.alloc() as &SpecialSecret
    s.special.kind = KIND_SPECIAL_SECRET
    s.size = size
    unlock(&mheap_.speciallock)
    addspecial(p, &s.special, false)
}

// secret_get_stack returns the memory range of the
// current task's stack.
// For testing only.
// Note that this is kind of tricky, as the task can
// be copied and/or exit before the result is used, at which
// point it may no longer be valid.
//go:linkname secret_get_stack runtime/secret.getStack
function secret_get_stack() -> (uintptr, uintptr) {
    let gp = getg()
    return (gp.stack.lo, gp.stack.hi)
}

//go:linkname erase_secrets_signal_stk runtime.eraseSecretsSignalStk
// erase any secrets that may have been spilled onto the signal stack during
// signal handling. Must be called on g0 or inside STW to make sure we don't
// get rescheduled onto a different M.
//go:nosplit
function erase_secrets_signal_stk() {
    let mutable mp = getg().m
    if mp.signal_secret {
        mp.signal_secret = false
        let size = mp.gsignal.stack.hi - mp.gsignal.stack.lo
        memclr_no_heap_pointers(mp.gsignal.stack.lo as unsafe::Pointer, size)
    }
}

// return a slice of all Ms signal stacks
// For testing only.
//go:linkname secret_append_signal_stacks runtime/secret.appendSignalStacks
function secret_append_signal_stacks(mutable sigstacks: [Stack]) -> [Stack] {
    let stw = stop_the_world(STW_ALL_THREADS_SYSCALL)
    allocm_lock.lock()
    acquirem()
    {
        let mutable mp = allm
        while mp != nil {
            sigstacks = sigstacks.appending(mp.gsignal.stack)
            mp = mp.alllink
        }
    }
    releasem(getg().m)
    allocm_lock.unlock()
    start_the_world(stw)
    return sigstacks
}
