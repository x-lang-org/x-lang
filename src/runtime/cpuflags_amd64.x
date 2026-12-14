// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/cpuflags_amd64.go
module runtime

import internal.cpu
import unsafe as _

//go:linkname memmove_bits runtime.memmoveBits
let mutable memmove_bits: uint8

// AVX_SUPPORTED indicates that the CPU supports AVX instructions.
const AVX_SUPPORTED = 1 << 0

// REPMOVS_PREFERRED indicates that REP MOVSx instruction is more
// efficient on the CPU.
const REPMOVS_PREFERRED = 1 << 1

function init() {
    let is_erms_nice_cpu = is_intel
    let use_repmov = is_erms_nice_cpu and cpu::x86.has_erms and cpu::x86.has_fsrm
    if cpu::x86.has_avx {
        memmove_bits |= AVX_SUPPORTED
    }
    if use_repmov {
        memmove_bits |= REPMOVS_PREFERRED
    }
}
