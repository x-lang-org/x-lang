// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/runtime/gc/scan/expand_amd64.go
module scan

import internal.runtime.gc

// expand_avx512 expands each bit in packed into f consecutive bits in unpacked,
// where f is the word size of objects in sizeClass.
// This is a testing entrypoint to the expanders used by scanSpanPacked*.
//go:noescape
export extern function expand_avx512(size_class: integer, packed: &gc::ObjMask, unpacked: &gc::PtrMask)

// gc_expanders_avx512 is the PCs of expander functions. These cannot be called directly
// as they don't follow the Go ABI, but you can use this to check if a given
// expander PC is 0.
// It is defined in assembly.
let mutable gc_expanders_avx512: [uintptr; 68] = ([uintptr; 68])::zero()
