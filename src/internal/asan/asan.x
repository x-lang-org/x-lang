// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build asan

// Translated from go1.27.5 src/internal/asan/asan.go
module asan

import unsafe

export const ENABLED = true

//go:linkname Read runtime.asanread
export extern function read(addr: unsafe::Pointer, len: uintptr)

//go:linkname Write runtime.asanwrite
export extern function write(addr: unsafe::Pointer, len: uintptr)
