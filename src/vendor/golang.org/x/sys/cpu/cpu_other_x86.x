// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build 386 || amd64p32 || (amd64 && (!darwin || !gc))

// Translated from go1.27.5 src/vendor/golang.org/x/sys/cpu/cpu_other_x86.go
module cpu

import unsafe as _

//go:linkname darwin_supports_avx512 golang.org/x/sys/cpu.darwinSupportsAVX512
function darwin_supports_avx512() -> boolean {
    panic("only implemented for gc && amd64 && darwin")
}
