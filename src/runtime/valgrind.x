// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build valgrind && linux && (arm64 || amd64)

// Translated from go1.27.5 src/runtime/valgrind.go
module runtime

import unsafe

const VALGRINDENABLED = true

// Valgrind request IDs, copied from valgrind/valgrind.h.
const VG_USERREQ_MALLOCLIKE_BLOCK = 0x1301

const VG_USERREQ_FREELIKE_BLOCK = 0x1302

const VG_USERREQ_CREATE_MEMPOOL = 0x1303

const VG_USERREQ_MEMPOOL_ALLOC = 0x1305

const VG_USERREQ_MEMPOOL_FREE = 0x1306

const VG_USERREQ_STACK_REGISTER = 0x1501

const VG_USERREQ_STACK_DEREGISTER = 0x1502

const VG_USERREQ_STACK_CHANGE = 0x1503

// Memcheck request IDs are offset from ('M'&0xff) << 24 | ('C'&0xff) << 16, or 0x4d430000,
// copied from valgrind/memcheck.h.
const VG_USERREQ_MAKE_MEM_NOACCESS = 1296236544

const VG_USERREQ_MAKE_MEM_UNDEFINED = 1296236545

const VG_USERREQ_MAKE_MEM_DEFINED = 1296236546

// VALGRIND_CREATE_MEMPOOL_EXT flags, copied from valgrind/valgrind.h.
const VALGRIND_MEMPOOL_AUTO_FREE = 1

const VALGRIND_MEMPOOL_METAPOOL = 2

//go:linkname valgrind_client_request runtime.valgrindClientRequest
//go:noescape
extern function valgrind_client_request(_: uintptr, _: uintptr, _: uintptr, _: uintptr, _: uintptr, _: uintptr) -> uintptr

//go:linkname valgrind_register_stack runtime.valgrindRegisterStack
//go:nosplit
function valgrind_register_stack(start: unsafe::Pointer, end: unsafe::Pointer) -> uintptr {
    return valgrind_client_request(VG_USERREQ_STACK_REGISTER, start as uintptr, end as uintptr, 0, 0, 0)
}

//go:linkname valgrind_deregister_stack runtime.valgrindDeregisterStack
//go:nosplit
function valgrind_deregister_stack(id: uintptr) {
    valgrind_client_request(VG_USERREQ_STACK_DEREGISTER, id, 0, 0, 0, 0)
}

//go:linkname valgrind_change_stack runtime.valgrindChangeStack
//go:nosplit
function valgrind_change_stack(id: uintptr, start: unsafe::Pointer, end: unsafe::Pointer) {
    valgrind_client_request(VG_USERREQ_STACK_CHANGE, id, start as uintptr, end as uintptr, 0, 0)
}

//go:linkname valgrind_malloc runtime.valgrindMalloc
//go:nosplit
function valgrind_malloc(addr: unsafe::Pointer, size: uintptr) {
    valgrind_client_request(VG_USERREQ_MALLOCLIKE_BLOCK, addr as uintptr, size, 0, 1, 0)
}

//go:linkname valgrind_free runtime.valgrindFree
//go:nosplit
function valgrind_free(addr: unsafe::Pointer) {
    valgrind_client_request(VG_USERREQ_FREELIKE_BLOCK, addr as uintptr, 0, 0, 0, 0)
}

//go:linkname valgrind_create_mempool runtime.valgrindCreateMempool
//go:nosplit
function valgrind_create_mempool(addr: unsafe::Pointer) {
    valgrind_client_request(VG_USERREQ_CREATE_MEMPOOL, addr as uintptr, 0, 1, VALGRIND_MEMPOOL_AUTO_FREE | VALGRIND_MEMPOOL_METAPOOL, 0)
}

//go:linkname valgrind_mempool_malloc runtime.valgrindMempoolMalloc
//go:nosplit
function valgrind_mempool_malloc(pool: unsafe::Pointer, addr: unsafe::Pointer, size: uintptr) {
    valgrind_client_request(VG_USERREQ_MEMPOOL_ALLOC, pool as uintptr, addr as uintptr, size, 0, 0)
}

//go:linkname valgrind_mempool_free runtime.valgrindMempoolFree
//go:nosplit
function valgrind_mempool_free(pool: unsafe::Pointer, addr: unsafe::Pointer) {
    valgrind_client_request(VG_USERREQ_MEMPOOL_FREE, pool as uintptr, addr as uintptr, 0, 0, 0)
}

//go:linkname valgrind_make_mem_undefined runtime.valgrindMakeMemUndefined
//go:nosplit
function valgrind_make_mem_undefined(addr: unsafe::Pointer, size: uintptr) {
    valgrind_client_request(VG_USERREQ_MAKE_MEM_UNDEFINED, addr as uintptr, size, 0, 0, 0)
}

//go:linkname valgrind_make_mem_defined runtime.valgrindMakeMemDefined
//go:nosplit
function valgrind_make_mem_defined(addr: unsafe::Pointer, size: uintptr) {
    valgrind_client_request(VG_USERREQ_MAKE_MEM_DEFINED, addr as uintptr, size, 0, 0, 0)
}

//go:linkname valgrind_make_mem_no_access runtime.valgrindMakeMemNoAccess
//go:nosplit
function valgrind_make_mem_no_access(addr: unsafe::Pointer, size: uintptr) {
    valgrind_client_request(VG_USERREQ_MAKE_MEM_NOACCESS, addr as uintptr, size, 0, 0, 0)
}
