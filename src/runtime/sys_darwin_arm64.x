// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/sys_darwin_arm64.go
module runtime

import internal.abi
import internal.goarch
import unsafe

//go:nosplit
//go:cgo_unsafe_args
function g0_pthread_key_create(mutable k: &Pthreadkey, destructor: uintptr) -> int32 {
    let ret = asmcgocall(abi::func_pcabi0(pthread_key_create_trampoline) as unsafe::Pointer, (&k) as unsafe::Pointer)
    keep_alive(k)
    return ret
}

extern function pthread_key_create_trampoline()

//go:nosplit
//go:cgo_unsafe_args
function g0_pthread_setspecific(mutable k: Pthreadkey, value: uintptr) -> int32 {
    return asmcgocall(abi::func_pcabi0(pthread_setspecific_trampoline) as unsafe::Pointer, (&k) as unsafe::Pointer)
}

extern function pthread_setspecific_trampoline()

// tlsinit allocates a thread-local storage slot for g.
// It finds the first available slot using pthread_key_create and uses
// it as the offset value for runtime.tlsg.
// This runs at startup on g0 stack, but before g is set, so it must
// not split stack (transitively). g is expected to be nil, so things
// (e.g. asmcgocall) will skip saving or reading g.
//go:nosplit
function tlsinit(mutable tlsg: &uintptr, tlsbase: &[uintptr; PTHREAD_KEYS_MAX]) {
    let mutable k: Pthreadkey = 0
    let mutable err = g0_pthread_key_create(&k, 0)
    if err != 0 {
        abort()
    }
    const MAGIC = 0xc476c475c47957
    err = g0_pthread_setspecific(k, MAGIC)
    if err != 0 {
        abort()
    }
    for (i, x) in tlsbase {
        if x == MAGIC {
            *tlsg = (i * goarch::PTR_SIZE) as uintptr
            g0_pthread_setspecific(k, 0)
            return
        }
    }
    abort()
}

//go:cgo_import_dynamic libc_pthread_key_create pthread_key_create "/usr/lib/libSystem.B.dylib"
//go:cgo_import_dynamic libc_pthread_setspecific pthread_setspecific "/usr/lib/libSystem.B.dylib"
