// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Support for memory sanitizer. See runtime/cx/mmap.go.
//x:build (linux && (amd64 || arm64 || loong64)) || (freebsd && amd64)

// X 0.0.3 — src/runtime/cx_mmap.x
module runtime

import unsafe

// cx_mmap is filled in by runtime/cx when it is linked into the
// program, so it is only non-nil when using cx.
//x:linkname cx_mmap _cx_mmap
let mutable cx_mmap: unsafe::Pointer

// cx_munmap is filled in by runtime/cx when it is linked into the
// program, so it is only non-nil when using cx.
//x:linkname cx_munmap _cx_munmap
let mutable cx_munmap: unsafe::Pointer

//x:linkname mmap_inner runtime.mmap
// mmap_inner is used to route the mmap system call through C code when using cx, to
// support sanitizer interceptors. Don't allow stack splits, since this function
// (used by sysAlloc) is called in a lot of low-level parts of the runtime and
// callers often assume it won't acquire any locks.
//x:nosplit
function mmap_inner(addr: unsafe::Pointer, n: uintptr, prot: int32, flags: int32, fd: int32, off: uint32) -> (unsafe::Pointer, integer) {
    if cx_mmap != nil {
        let mutable ret: uintptr = 0
        systemstack(function() {
            ret = call_cx_mmap(addr, n, prot, flags, fd, off)
        })
        if ret < 4096 {
            return (nil, ret as integer)
        }
        return (ret as unsafe::Pointer, 0)
    }
    return sys_mmap(addr, n, prot, flags, fd, off)
}

//x:linkname munmap_inner runtime.munmap
function munmap_inner(addr: unsafe::Pointer, n: uintptr) {
    if cx_munmap != nil {
        systemstack(function() {
            call_cx_munmap(addr, n)
        })
        return
    }
    sys_munmap(addr, n)
}

//x:linkname sys_mmap runtime.sysMmap
// sys_mmap calls the mmap system call. It is implemented in assembly.
extern function sys_mmap(addr: unsafe::Pointer, n: uintptr, prot: int32, flags: int32, fd: int32, off: uint32) -> (unsafe::Pointer, integer)

//x:linkname call_cx_mmap runtime.callCxMmap
// call_cx_mmap calls the mmap function in the runtime/cx package
// using the GCC calling convention. It is implemented in assembly.
extern function call_cx_mmap(addr: unsafe::Pointer, n: uintptr, prot: int32, flags: int32, fd: int32, off: uint32) -> uintptr

//x:linkname sys_munmap runtime.sysMunmap
// sys_munmap calls the munmap system call. It is implemented in assembly.
extern function sys_munmap(addr: unsafe::Pointer, n: uintptr)

//x:linkname call_cx_munmap runtime.callCxMunmap
// call_cx_munmap calls the munmap function in the runtime/cx package
// using the GCC calling convention. It is implemented in assembly.
extern function call_cx_munmap(addr: unsafe::Pointer, n: uintptr)
