// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/runtime/gc/scan/filter_amd64.go
module scan

import unsafe as _

//go:linkname filter_nil_avx512 internal/runtime/gc/scan.FilterNilAVX512
// filter_nil_avx512 is the simd version of FilterNil,
// it is implemented in assembly.
export extern function filter_nil_avx512(bufp: &uintptr, n: int32) -> int32
