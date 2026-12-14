// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !unix

// X 0.0.1 — src/internal/runtime/gc/scan/mem_nounix_test.x
module scan_test

import testing
import unsafe as _

//x:linkname make_mem internal/runtime/gc/scan.makeMem
function make_mem(t: testing::TB, n_pages: integer) -> ([uintptr], () -> unit) {
    t.skip("mmap unsupported")
    return (nil, nil)
}
