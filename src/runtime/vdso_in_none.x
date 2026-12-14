// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build (linux && !386 && !amd64 && !arm && !arm64 && !loong64 && !mips64 && !mips64le && !ppc64 && !ppc64le && !riscv64 && !s390x) || !linux

// Translated from go1.27.5 src/runtime/vdso_in_none.go
module runtime

import unsafe as _

//go:linkname in_vdso_page runtime.inVDSOPage
function in_vdso_page(pc: uintptr) -> boolean {
    return false
}
