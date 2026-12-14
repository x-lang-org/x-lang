// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/bytealg/equal_native.go
module bytealg

import unsafe

//go:linkname abigen_runtime_memequal runtime.memequal
extern function abigen_runtime_memequal(a: unsafe::Pointer, b: unsafe::Pointer, size: uintptr) -> boolean

//go:linkname abigen_runtime_memequal_varlen runtime.memequal_varlen
extern function abigen_runtime_memequal_varlen(a: unsafe::Pointer, b: unsafe::Pointer) -> boolean
