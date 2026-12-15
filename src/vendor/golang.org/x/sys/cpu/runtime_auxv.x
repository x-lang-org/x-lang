// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/vendor/golang.org/x/sys/cpu/runtime_auxv.x
module cpu

import unsafe as _

//x:linkname get_auxv_fn vendor/golang.org/x/sys/cpu.getAuxvFn
// get_auxv_fn is non-nil on Go 1.21+ (via runtime_auxv_go121.go init)
// on platforms that use auxv.
let mutable get_auxv_fn: () -> [uintptr]

//x:linkname get_auxv vendor/golang.org/x/sys/cpu.getAuxv
function get_auxv() -> [uintptr] {
    if get_auxv_fn == nil {
        return nil
    }
    return get_auxv_fn()
}
