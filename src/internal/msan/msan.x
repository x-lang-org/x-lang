// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build msan

// X 0.0.1 — src/internal/msan/msan.x
module msan

import unsafe

export const ENABLED = true

//x:linkname read runtime.msanread
export extern function read(addr: unsafe::Pointer, sz: uintptr)

//x:linkname write runtime.msanwrite
export extern function write(addr: unsafe::Pointer, sz: uintptr)

//x:linkname malloc runtime.msanmalloc
export extern function malloc(addr: unsafe::Pointer, sz: uintptr)

//x:linkname free runtime.msanfree
export extern function free(addr: unsafe::Pointer, sz: uintptr)

//x:linkname move runtime.msanmove
export extern function move(dst: unsafe::Pointer, src: unsafe::Pointer, sz: uintptr)
