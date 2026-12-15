// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !race

// X 0.0.2 — src/internal/race/norace.x
module race

import internal.abi
import unsafe

export const ENABLED = false

export function acquire(addr: unsafe::Pointer) {
}

export function release(addr: unsafe::Pointer) {
}

export function release_merge(addr: unsafe::Pointer) {
}

export function disable() {
}

export function enable() {
}

export function read(addr: unsafe::Pointer) {
}

export function read_pc(addr: unsafe::Pointer, callerpc: uintptr, pc: uintptr) {
}

export function read_object_pc(t: &abi::Type, addr: unsafe::Pointer, callerpc: uintptr, pc: uintptr) {
}

export function write(addr: unsafe::Pointer) {
}

export function write_pc(addr: unsafe::Pointer, callerpc: uintptr, pc: uintptr) {
}

export function write_object_pc(t: &abi::Type, addr: unsafe::Pointer, callerpc: uintptr, pc: uintptr) {
}

export function read_range(addr: unsafe::Pointer, len: integer) {
}

export function write_range(addr: unsafe::Pointer, len: integer) {
}

export function errors() -> integer {
    return 0
}
