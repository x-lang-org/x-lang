// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build plan9

// X 0.0.2 — src/runtime/malloc_tables_plan9.x
module runtime

import unsafe

//x:linkname malloc_scan_table runtime.mallocScanTable
let mutable malloc_scan_table: [(uintptr, &Type, boolean) -> unsafe::Pointer]

//x:linkname malloc_no_scan_table runtime.mallocNoScanTable
let mutable malloc_no_scan_table: [(uintptr, &Type, boolean) -> unsafe::Pointer]
