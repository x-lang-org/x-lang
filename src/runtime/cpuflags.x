// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/cpuflags.go
module runtime

import internal.cpu
import unsafe

const OFFSET_X86_HAS_AVX = unsafe::offsetof(cpu::x86.has_avx)

const OFFSET_X86_HAS_AVX2 = unsafe::offsetof(cpu::x86.has_avx2)

const OFFSET_X86_HAS_AVX512 = unsafe::offsetof(cpu::x86.has_avx512)

const OFFSET_X86_HAS_ERMS = unsafe::offsetof(cpu::x86.has_erms)

const OFFSET_X86_HAS_RDTSCP = unsafe::offsetof(cpu::x86.has_rdtscp)

const OFFSET_ARM_HAS_IDIVA = unsafe::offsetof(cpu::arm.has_idiva)

const OFFSET_MIPS64_X_HAS_MSA = unsafe::offsetof(cpu::mips64_x.has_msa)

const OFFSET_LOONG64_HAS_LSX = unsafe::offsetof(cpu::loong64.has_lsx)

const OFFSET_LOONG64_HAS_LASX = unsafe::offsetof(cpu::loong64.has_lasx)

// Set in runtime.cpuinit.
// TODO: deprecate these; use internal/cpu directly.
let mutable x86_has_avx: boolean = false

let mutable x86_has_fma: boolean = false

let mutable x86_has_popcnt: boolean = false

let mutable x86_has_sse41: boolean = false

let mutable arm_has_vf_pv4: boolean = false

let mutable arm64_has_atomics: boolean = false

let mutable loong64_has_lamcas: boolean = false

let mutable loong64_has_lam_bh: boolean = false

let mutable loong64_has_dbar_hints: boolean = false

let mutable loong64_has_lsx: boolean = false

let mutable riscv64_has_zbb: boolean = false
