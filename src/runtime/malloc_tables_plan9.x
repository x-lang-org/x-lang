// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build plan9

// Translated from go1.27.5 src/runtime/malloc_tables_plan9.go
module runtime

import unsafe

let mutable malloc_scan_table: [(uintptr, &Type, boolean) -> unsafe::Pointer] = nil

let mutable malloc_no_scan_table: [(uintptr, &Type, boolean) -> unsafe::Pointer] = nil
