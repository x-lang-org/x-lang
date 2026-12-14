// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !386 && !amd64

// Translated from go1.27.5 src/internal/cpu/datacache_unsupported.go
module cpu

import unsafe as _

//go:linkname data_cache_sizes internal/cpu.DataCacheSizes
export function data_cache_sizes() -> [uintptr] {
    return nil
}
