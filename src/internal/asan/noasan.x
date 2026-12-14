// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !asan

// Translated from go1.27.5 src/internal/asan/noasan.go
module asan

import unsafe

export const ENABLED = false

export function read(addr: unsafe::Pointer, len: uintptr) {
}

export function write(addr: unsafe::Pointer, len: uintptr) {
}
