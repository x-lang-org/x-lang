// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !386 && !amd64

// X 0.0.1 — src/internal/cpu/datacache_unsupported.x
module cpu

import unsafe as _

//x:linkname data_cache_sizes internal/cpu.DataCacheSizes
export function data_cache_sizes() -> [uintptr] {
    return nil
}
