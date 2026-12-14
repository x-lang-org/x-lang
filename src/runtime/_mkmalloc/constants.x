// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/_mkmalloc/constants.go
module main

// Constants that we use and will transfer to the runtime.
const MIN_HEAP_ALIGN = 8

const MAX_SMALL_SIZE = 32 << 10

const SMALL_SIZE_DIV = 8

const SMALL_SIZE_MAX = 1024

const LARGE_SIZE_DIV = 128

const PAGE_SHIFT = 13

const TINY_SIZE = 16

// Derived constants.
const PAGE_SIZE = 1 << PAGE_SHIFT

const MAX_PTR_SIZE = max(4, 8)

const MAX_PTR_BITS = 8 * MAX_PTR_SIZE

// Maximum size to generate size specialized functions for.
// We've seen very limited benefit for specialized functions for larger
// size classes, and with the wrapper they are sometimes slower
// than the non-specialized functions.
// This must match the constant in the compiler.
const SPECIALIZED_MALLOC_MAX = 80
