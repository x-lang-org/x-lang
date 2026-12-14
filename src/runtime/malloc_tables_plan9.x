// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build plan9

// Translated from go1.27.5 src/runtime/malloc_tables_plan9.go
module runtime

import unsafe

//go:linkname malloc_scan_table runtime.mallocScanTable
let mutable malloc_scan_table: [(uintptr, &Type, boolean) -> unsafe::Pointer]

//go:linkname malloc_no_scan_table runtime.mallocNoScanTable
let mutable malloc_no_scan_table: [(uintptr, &Type, boolean) -> unsafe::Pointer]
