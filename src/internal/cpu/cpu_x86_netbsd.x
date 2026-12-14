// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build (386 || amd64) && netbsd

// Translated from go1.27.5 src/internal/cpu/cpu_x86_netbsd.go
module cpu

import unsafe as _

//go:linkname os_init internal/cpu.osInit
function os_init() {
    x86.has_avx = false
    x86.has_avx2 = false
    x86.has_avxvnni = false
    x86.has_avx512 = false
    x86.has_avx512_f = false
    x86.has_avx512_cd = false
    x86.has_avx512_bw = false
    x86.has_avx512_dq = false
    x86.has_avx512_vl = false
    x86.has_avx512_gfni = false
    x86.has_avx512_vaes = false
    x86.has_avx512_vnni = false
    x86.has_avx512_vbmi = false
    x86.has_avx512_vbmi2 = false
    x86.has_avx512_bitalg = false
    x86.has_avx512_vpopcntdq = false
    x86.has_avx512_vpclmulqdq = false
}
