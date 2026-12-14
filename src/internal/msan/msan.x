// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build msan

// Translated from go1.27.5 src/internal/msan/msan.go
module msan

import unsafe

export const ENABLED = true

//go:linkname Read runtime.msanread
export extern function read(addr: unsafe::Pointer, sz: uintptr)

//go:linkname Write runtime.msanwrite
export extern function write(addr: unsafe::Pointer, sz: uintptr)

//go:linkname Malloc runtime.msanmalloc
export extern function malloc(addr: unsafe::Pointer, sz: uintptr)

//go:linkname Free runtime.msanfree
export extern function free(addr: unsafe::Pointer, sz: uintptr)

//go:linkname Move runtime.msanmove
export extern function move(dst: unsafe::Pointer, src: unsafe::Pointer, sz: uintptr)
