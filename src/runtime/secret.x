// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build (amd64 || arm64) && linux

// X 0.0.2 — src/runtime/secret.x
module runtime

import internal.goarch
import unsafe

//x:linkname secret_count runtime/secret.count
function secret_count() -> int32 {
    return getg_inner().secret
}

//x:linkname secret_inc runtime/secret.inc
function secret_inc() {
    let mutable gp = getg_inner()
    gp.secret += 1
}

//x:linkname secret_dec runtime/secret.dec
function secret_dec() {
    let mutable gp = getg_inner()
    gp.secret -= 1
}

//x:linkname secret_erase_secrets runtime/secret.eraseSecrets
function secret_erase_secrets() {
    let lo = getg_inner().stack.lo
    systemstack(function() {
        let mp = acquirem_inner()
        let mutable sp = mp.curg.sched.sp
        sp -= goarch::PTR_SIZE
        memclr_no_heap_pointers_inner(lo as unsafe::Pointer, sp - lo)
        releasem_inner(mp)
    })
}

//x:linkname add_secret runtime.addSecret
// add_secret records the fact that we need to zero p immediately
// when it is freed.
function add_secret(p: unsafe::Pointer, size: uintptr) {
    lock_inner(&mheap_.speciallock)
    let mutable s = mheap_.special_secret_alloc.alloc() as &SpecialSecret
    s.special.kind = KIND_SPECIAL_SECRET
    s.size = size
    unlock_inner(&mheap_.speciallock)
    addspecial(p, &s.special, false)
}

// secret_get_stack returns the memory range of the
// current task's stack.
// For testing only.
// Note that this is kind of tricky, as the task can
// be copied and/or exit before the result is used, at which
// point it may no longer be valid.
//x:linkname secret_get_stack runtime/secret.getStack
function secret_get_stack() -> (uintptr, uintptr) {
    let gp = getg_inner()
    return (gp.stack.lo, gp.stack.hi)
}

//x:linkname erase_secrets_signal_stk runtime.eraseSecretsSignalStk
// erase any secrets that may have been spilled onto the signal stack during
// signal handling. Must be called on g0 or inside STW to make sure we don't
// get rescheduled onto a different M.
//x:nosplit
function erase_secrets_signal_stk() {
    let mutable mp = getg_inner().m
    if mp.signal_secret {
        mp.signal_secret = false
        let size = mp.gsignal.stack.hi - mp.gsignal.stack.lo
        memclr_no_heap_pointers_inner(mp.gsignal.stack.lo as unsafe::Pointer, size)
    }
}

// return a slice of all Ms signal stacks
// For testing only.
//x:linkname secret_append_signal_stacks runtime/secret.appendSignalStacks
function secret_append_signal_stacks(mutable sigstacks: [Stack]) -> [Stack] {
    let stw = stop_the_world(STW_ALL_THREADS_SYSCALL)
    allocm_lock.lock()
    acquirem_inner()
    {
        let mutable mp = allm
        while mp != nil {
            sigstacks = sigstacks.appending(mp.gsignal.stack)
            mp = mp.alllink
        }
    }
    releasem_inner(getg_inner().m)
    allocm_lock.unlock()
    start_the_world(stw)
    return sigstacks
}
