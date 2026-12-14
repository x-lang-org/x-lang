// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build linux && !arm && !arm64 && !loong64 && !mips64 && !mips64le && !ppc64 && !ppc64le && !s390x && !riscv64

// X 0.0.1 — src/vendor/golang.org/x/sys/cpu/cpu_linux_noinit.x
module cpu

function doinit() {
}
