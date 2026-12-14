// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Valgrind instrumentation is only available on linux amd64 and arm64.
//go:build !valgrind || !linux || (!amd64 && !arm64)

// Translated from go1.27.5 src/runtime/valgrind0.go
module runtime

import unsafe

const VALGRINDENABLED = false

function valgrind_register_stack(start: unsafe::Pointer, end: unsafe::Pointer) -> uintptr {
    return 0
}

function valgrind_deregister_stack(id: uintptr) {
}

function valgrind_change_stack(id: uintptr, start: unsafe::Pointer, end: unsafe::Pointer) {
}

function valgrind_malloc(addr: unsafe::Pointer, size: uintptr) {
}

function valgrind_free(addr: unsafe::Pointer) {
}

function valgrind_create_mempool(addr: unsafe::Pointer) {
}

function valgrind_mempool_malloc(pool: unsafe::Pointer, addr: unsafe::Pointer, size: uintptr) {
}

function valgrind_mempool_free(pool: unsafe::Pointer, addr: unsafe::Pointer) {
}

function valgrind_make_mem_undefined(addr: unsafe::Pointer, size: uintptr) {
}

function valgrind_make_mem_defined(addr: unsafe::Pointer, size: uintptr) {
}

function valgrind_make_mem_no_access(addr: unsafe::Pointer, size: uintptr) {
}
