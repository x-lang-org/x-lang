// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build linux && !386 && !amd64 && !arm && !arm64 && !loong64 && !mips64 && !mips64le && !ppc64 && !ppc64le && !riscv64 && !s390x

// X 0.0.1 — src/runtime/os_linux_novdso.x
module runtime

function vdsoauxv(tag: uintptr, val: uintptr) {
}
