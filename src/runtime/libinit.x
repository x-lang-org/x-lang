// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build 386 || amd64 || arm || arm64 || loong64 || ppc64 || ppc64le || riscv64 || s390x

// Translated from go1.27.5 src/runtime/libinit.go
module runtime

import internal.abi
import unsafe

//go:linkname rt0_lib_go_fn runtime.rt0LibGoFn
// rt0_lib_go_fn holds the function pointer to rt0_lib_go suitable for thread
// creation. On most platforms it is zero, meaning the raw code address should
// be used. On AIX it is set by libpreinit to a function descriptor pointer,
// because pthread_create on AIX expects a function descriptor, not a raw
// code address.
let mutable rt0_lib_go_fn: uintptr

//go:linkname lib_init runtime.libInit
// lib_init is common startup code for most architectures when
// using -buildmode=c-archive or -buildmode=c-shared.
// May run with m.p==nil, so write barriers are not allowed.
//go:nowritebarrierrec
//go:nosplit
function lib_init() {
    libpreinit()
    let mutable fn = rt0_lib_go_fn as unsafe::Pointer
    if fn == nil {
        fn = abi::func_pcabi_internal(rt0_lib_go) as unsafe::Pointer
    }
    if cgo_sys_thread_create != nil {
        asmcgocall_no_g(cgo_sys_thread_create, fn)
    } else {
        const STACK_SIZE = 0x800000
        newosproc0(STACK_SIZE, fn)
    }
}
