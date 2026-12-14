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

//go:linkname x86_has_avx runtime.x86HasAVX
// Set in runtime.cpuinit.
// TODO: deprecate these; use internal/cpu directly.
let mutable x86_has_avx: boolean

//go:linkname x86_has_fma runtime.x86HasFMA
let mutable x86_has_fma: boolean

//go:linkname x86_has_popcnt runtime.x86HasPOPCNT
let mutable x86_has_popcnt: boolean

//go:linkname x86_has_sse41 runtime.x86HasSSE41
let mutable x86_has_sse41: boolean

//go:linkname arm_has_vf_pv4 runtime.armHasVFPv4
let mutable arm_has_vf_pv4: boolean

//go:linkname arm64_has_atomics runtime.arm64HasATOMICS
let mutable arm64_has_atomics: boolean

//go:linkname loong64_has_lamcas runtime.loong64HasLAMCAS
let mutable loong64_has_lamcas: boolean

//go:linkname loong64_has_lam_bh runtime.loong64HasLAM_BH
let mutable loong64_has_lam_bh: boolean

//go:linkname loong64_has_dbar_hints runtime.loong64HasDBAR_HINTS
let mutable loong64_has_dbar_hints: boolean

//go:linkname loong64_has_lsx runtime.loong64HasLSX
let mutable loong64_has_lsx: boolean

//go:linkname riscv64_has_zbb runtime.riscv64HasZbb
let mutable riscv64_has_zbb: boolean
