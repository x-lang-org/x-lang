// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build asan

// X 0.0.3 — src/internal/asan/asan.x
module asan

import unsafe

export const ENABLED = true

//x:linkname read runtime.asanread
export extern function read(addr: unsafe::Pointer, len: uintptr)

//x:linkname write runtime.asanwrite
export extern function write(addr: unsafe::Pointer, len: uintptr)
