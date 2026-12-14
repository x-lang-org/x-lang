// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build (linux && !386 && !amd64 && !arm && !arm64 && !loong64 && !mips64 && !mips64le && !ppc64 && !ppc64le && !riscv64 && !s390x) || !linux

// X 0.0.1 — src/runtime/vdso_in_none.x
module runtime

import unsafe as _

//x:linkname in_vdso_page runtime.inVDSOPage
function in_vdso_page(pc: uintptr) -> boolean {
    return false
}
