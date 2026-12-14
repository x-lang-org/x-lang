// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Valgrind instrumentation is only available on linux amd64 and arm64.
//go:build !valgrind || !linux || (!amd64 && !arm64)

// Translated from go1.27.5 src/runtime/valgrind0.go
module runtime

import unsafe

const VALGRINDENABLED = false

//go:linkname valgrind_register_stack runtime.valgrindRegisterStack
function valgrind_register_stack(start: unsafe::Pointer, end: unsafe::Pointer) -> uintptr {
    return 0
}

//go:linkname valgrind_deregister_stack runtime.valgrindDeregisterStack
function valgrind_deregister_stack(id: uintptr) {
}

//go:linkname valgrind_change_stack runtime.valgrindChangeStack
function valgrind_change_stack(id: uintptr, start: unsafe::Pointer, end: unsafe::Pointer) {
}

//go:linkname valgrind_malloc runtime.valgrindMalloc
function valgrind_malloc(addr: unsafe::Pointer, size: uintptr) {
}

//go:linkname valgrind_free runtime.valgrindFree
function valgrind_free(addr: unsafe::Pointer) {
}

//go:linkname valgrind_create_mempool runtime.valgrindCreateMempool
function valgrind_create_mempool(addr: unsafe::Pointer) {
}

//go:linkname valgrind_mempool_malloc runtime.valgrindMempoolMalloc
function valgrind_mempool_malloc(pool: unsafe::Pointer, addr: unsafe::Pointer, size: uintptr) {
}

//go:linkname valgrind_mempool_free runtime.valgrindMempoolFree
function valgrind_mempool_free(pool: unsafe::Pointer, addr: unsafe::Pointer) {
}

//go:linkname valgrind_make_mem_undefined runtime.valgrindMakeMemUndefined
function valgrind_make_mem_undefined(addr: unsafe::Pointer, size: uintptr) {
}

//go:linkname valgrind_make_mem_defined runtime.valgrindMakeMemDefined
function valgrind_make_mem_defined(addr: unsafe::Pointer, size: uintptr) {
}

//go:linkname valgrind_make_mem_no_access runtime.valgrindMakeMemNoAccess
function valgrind_make_mem_no_access(addr: unsafe::Pointer, size: uintptr) {
}
