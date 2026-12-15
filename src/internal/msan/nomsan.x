// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !msan

// X 0.0.2 — src/internal/msan/nomsan.x
module msan

import unsafe

export const ENABLED = false

export function read(addr: unsafe::Pointer, sz: uintptr) {
}

export function write(addr: unsafe::Pointer, sz: uintptr) {
}

export function malloc(addr: unsafe::Pointer, sz: uintptr) {
}

export function free(addr: unsafe::Pointer, sz: uintptr) {
}

export function move(dst: unsafe::Pointer, src: unsafe::Pointer, sz: uintptr) {
}
