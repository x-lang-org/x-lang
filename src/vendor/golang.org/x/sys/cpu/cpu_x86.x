// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build 386 || amd64 || amd64p32

// X 0.0.2 — src/vendor/golang.org/x/sys/cpu/cpu_x86.x
module cpu

import runtime
import unsafe as _

const CACHE_LINE_SIZE = 64

//x:linkname init_options vendor/golang.org/x/sys/cpu.initOptions
function init_options() {
    options = [
        Option { name: "adx", feature: &x86.has_adx },
        Option { name: "aes", feature: &x86.has_aes },
        Option { name: "avx", feature: &x86.has_avx },
        Option { name: "avx2", feature: &x86.has_avx2 },
        Option { name: "avx512", feature: &x86.has_avx512 },
        Option { name: "avx512f", feature: &x86.has_avx512_f },
        Option { name: "avx512cd", feature: &x86.has_avx512_cd },
        Option { name: "avx512er", feature: &x86.has_avx512_er },
        Option { name: "avx512pf", feature: &x86.has_avx512_pf },
        Option { name: "avx512vl", feature: &x86.has_avx512_vl },
        Option { name: "avx512bw", feature: &x86.has_avx512_bw },
        Option { name: "avx512dq", feature: &x86.has_avx512_dq },
        Option { name: "avx512ifma", feature: &x86.has_avx512_ifma },
        Option { name: "avx512vbmi", feature: &x86.has_avx512_vbmi },
        Option { name: "avx512vnniw", feature: &x86.has_avx5124_vnniw },
        Option { name: "avx5124fmaps", feature: &x86.has_avx5124_fmaps },
        Option { name: "avx512vpopcntdq", feature: &x86.has_avx512_vpopcntdq },
        Option { name: "avx512vpclmulqdq", feature: &x86.has_avx512_vpclmulqdq },
        Option { name: "avx512vnni", feature: &x86.has_avx512_vnni },
        Option { name: "avx512gfni", feature: &x86.has_avx512_gfni },
        Option { name: "avx512vaes", feature: &x86.has_avx512_vaes },
        Option { name: "avx512vbmi2", feature: &x86.has_avx512_vbmi2 },
        Option { name: "avx512bitalg", feature: &x86.has_avx512_bitalg },
        Option { name: "avx512bf16", feature: &x86.has_avx512_bf16 },
        Option { name: "amxtile", feature: &x86.has_amx_tile },
        Option { name: "amxint8", feature: &x86.has_amx_int8 },
        Option { name: "amxbf16", feature: &x86.has_amxbf16 },
        Option { name: "bmi1", feature: &x86.has_bmi1 },
        Option { name: "bmi2", feature: &x86.has_bmi2 },
        Option { name: "cx16", feature: &x86.has_cx16 },
        Option { name: "erms", feature: &x86.has_erms },
        Option { name: "fma", feature: &x86.has_fma },
        Option { name: "osxsave", feature: &x86.has_osxsave },
        Option { name: "pclmulqdq", feature: &x86.has_pclmulqdq },
        Option { name: "popcnt", feature: &x86.has_popcnt },
        Option { name: "rdrand", feature: &x86.has_rdrand },
        Option { name: "rdseed", feature: &x86.has_rdseed },
        Option { name: "sse3", feature: &x86.has_sse3 },
        Option { name: "sse41", feature: &x86.has_sse41 },
        Option { name: "sse42", feature: &x86.has_sse42 },
        Option { name: "ssse3", feature: &x86.has_ssse3 },
        Option { name: "avxifma", feature: &x86.has_avxifma },
        Option { name: "avxvnni", feature: &x86.has_avxvnni },
        Option { name: "avxvnniint8", feature: &x86.has_avxvnni_int8 },
        Option { name: "sse2", feature: &x86.has_sse2, required: runtime::GOARCH == "amd64" }
    ]
}

//x:linkname arch_init vendor/golang.org/x/sys/cpu.archInit
function arch_init() {
    // eax bits
    const CPUID_AVXVNNI = 1 << 4
    // ecx bits
    const CPUID_SSE3 = 1 << 0
    const CPUID_PCLMULQDQ = 1 << 1
    const CPUID_AVX512_VBMI = 1 << 1
    const CPUID_AVX512_VBMI2 = 1 << 6
    const CPUID_SSSE3 = 1 << 9
    const CPUID_AVX512_GFNI = 1 << 8
    const CPUID_AVX512_VAES = 1 << 9
    const CPUID_AVX512_VNNI = 1 << 11
    const CPUID_AVX512_BITALG = 1 << 12
    const CPUID_FMA = 1 << 12
    const CPUID_AVX512_VPOPCNTDQ = 1 << 14
    const CPUID_SSE41 = 1 << 19
    const CPUID_SSE42 = 1 << 20
    const CPUID_POPCNT = 1 << 23
    const CPUID_AES = 1 << 25
    const CPUID_OSXSAVE = 1 << 27
    const CPUID_AVX = 1 << 28
    // "Extended Feature Flag" bits returned in EBX for CPUID EAX=0x7 ECX=0x0
    const CPUID_BMI1 = 1 << 3
    const CPUID_AVX2 = 1 << 5
    const CPUID_BMI2 = 1 << 8
    const CPUID_ERMS = 1 << 9
    const CPUID_AVX512_F = 1 << 16
    const CPUID_AVX512_DQ = 1 << 17
    const CPUID_ADX = 1 << 19
    const CPUID_AVX512_CD = 1 << 28
    const CPUID_SHA = 1 << 29
    const CPUID_AVX512_BW = 1 << 30
    const CPUID_AVX512_VL = 1 << 31
    // "Extended Feature Flag" bits returned in ECX for CPUID EAX=0x7 ECX=0x0
    const CPUID_AVX512_VBMI_1 = 1 << 1
    const CPUID_AVX512_VBMI2_1 = 1 << 6
    const CPUID_GFNI = 1 << 8
    const CPUID_AVX512_VPCLMULQDQ = 1 << 10
    const CPUID_AVX512_BITALG_1 = 1 << 12
    // edx bits
    const CPUID_FSRM = 1 << 4
    // edx bits for CPUID 0x80000001
    const CPUID_RDTSCP = 1 << 27
    // eax=1: edx
    const CPUID_SSE2 = 1 << 26
    // eax=1: ecx
    const CPUID_CX16 = 1 << 13
    const CPUID_RDRAND = 1 << 30
    // eax=7,ecx=0: ebx
    const CPUID_RDSEED = 1 << 18
    const CPUID_AVX512_IFMA = 1 << 21
    const CPUID_AVX512_PF = 1 << 26
    const CPUID_AVX512_ER = 1 << 27
    // eax=7,ecx=0: edx
    const CPUID_AVX5124_VNNIW = 1 << 2
    const CPUID_AVX5124_FMAPS = 1 << 3
    const CPUID_AMXBF16 = 1 << 22
    const CPUID_AMX_TILE = 1 << 24
    const CPUID_AMX_INT8 = 1 << 25
    // eax=7,ecx=1: eax
    const CPUID_AVX512_BF16 = 1 << 5
    const CPUID_AVXIFMA = 1 << 23
    // eax=7,ecx=1: edx
    const CPUID_AVXVNNI_INT8 = 1 << 4
    initialized = true
    let (max_id, _, _, _) = cpuid(0, 0)
    if max_id < 1 {
        return
    }
    let (_, _, ecx1, edx1) = cpuid(1, 0)
    x86.has_sse2 = is_set(edx1, CPUID_SSE2)
    x86.has_sse3 = is_set(ecx1, CPUID_SSE3)
    x86.has_pclmulqdq = is_set(ecx1, CPUID_PCLMULQDQ)
    x86.has_ssse3 = is_set(ecx1, CPUID_SSSE3)
    x86.has_fma = is_set(ecx1, CPUID_FMA)
    x86.has_cx16 = is_set(ecx1, CPUID_CX16)
    x86.has_sse41 = is_set(ecx1, CPUID_SSE41)
    x86.has_sse42 = is_set(ecx1, CPUID_SSE42)
    x86.has_popcnt = is_set(ecx1, CPUID_POPCNT)
    x86.has_aes = is_set(ecx1, CPUID_AES)
    x86.has_osxsave = is_set(ecx1, CPUID_OSXSAVE)
    x86.has_rdrand = is_set(ecx1, CPUID_RDRAND)
    let mutable os_supports_avx: boolean = false
    let mutable os_supports_avx512: boolean = false
    if x86.has_osxsave {
        let (eax, _) = xgetbv()
        os_supports_avx = is_set(eax, 1 << 1) and is_set(eax, 1 << 2)
        if runtime::GOOS == "darwin" {
            os_supports_avx512 = os_supports_avx and darwin_supports_avx512()
        } else {
            os_supports_avx512 = os_supports_avx and is_set(eax, 1 << 5) and is_set(eax, 1 << 6) and is_set(eax, 1 << 7)
        }
    }
    x86.has_avx = is_set(ecx1, CPUID_AVX) and os_supports_avx
    if max_id < 7 {
        return
    }
    let (eax7, ebx7, ecx7, edx7) = cpuid(7, 0)
    x86.has_bmi1 = is_set(ebx7, CPUID_BMI1)
    x86.has_avx2 = is_set(ebx7, CPUID_AVX2) and os_supports_avx
    x86.has_bmi2 = is_set(ebx7, CPUID_BMI2)
    x86.has_erms = is_set(ebx7, CPUID_ERMS)
    x86.has_rdseed = is_set(ebx7, CPUID_RDSEED)
    x86.has_adx = is_set(ebx7, CPUID_ADX)
    x86.has_avx512 = is_set(ebx7, CPUID_AVX512_F) and os_supports_avx512
    if x86.has_avx512 {
        x86.has_avx512_f = true
        x86.has_avx512_cd = is_set(ebx7, CPUID_AVX512_CD)
        x86.has_avx512_er = is_set(ebx7, CPUID_AVX512_ER)
        x86.has_avx512_pf = is_set(ebx7, CPUID_AVX512_PF)
        x86.has_avx512_vl = is_set(ebx7, CPUID_AVX512_VL)
        x86.has_avx512_bw = is_set(ebx7, CPUID_AVX512_BW)
        x86.has_avx512_dq = is_set(ebx7, CPUID_AVX512_DQ)
        x86.has_avx512_ifma = is_set(ebx7, CPUID_AVX512_IFMA)
        x86.has_avx512_vbmi = is_set(ecx7, CPUID_AVX512_VBMI_1)
        x86.has_avx5124_vnniw = is_set(edx7, CPUID_AVX5124_VNNIW)
        x86.has_avx5124_fmaps = is_set(edx7, CPUID_AVX5124_FMAPS)
        x86.has_avx512_vpopcntdq = is_set(ecx7, CPUID_AVX512_VPOPCNTDQ)
        x86.has_avx512_vpclmulqdq = is_set(ecx7, CPUID_AVX512_VPCLMULQDQ)
        x86.has_avx512_vnni = is_set(ecx7, CPUID_AVX512_VNNI)
        x86.has_avx512_gfni = is_set(ecx7, CPUID_AVX512_GFNI)
        x86.has_avx512_vaes = is_set(ecx7, CPUID_AVX512_VAES)
        x86.has_avx512_vbmi2 = is_set(ecx7, CPUID_AVX512_VBMI2)
        x86.has_avx512_bitalg = is_set(ecx7, CPUID_AVX512_BITALG)
    }
    x86.has_amx_tile = is_set(edx7, CPUID_AMX_TILE)
    x86.has_amx_int8 = is_set(edx7, CPUID_AMX_INT8)
    x86.has_amxbf16 = is_set(edx7, CPUID_AMXBF16)
    if eax7 >= 1 {
        let (eax71, _, _, edx71) = cpuid(7, 1)
        if x86.has_avx512 {
            x86.has_avx512_bf16 = is_set(eax71, CPUID_AVX512_BF16)
        }
        if x86.has_avx {
            x86.has_avxifma = is_set(eax71, CPUID_AVXIFMA)
            x86.has_avxvnni = is_set(eax71, CPUID_AVXVNNI)
            x86.has_avxvnni_int8 = is_set(edx71, CPUID_AVXVNNI_INT8)
        }
    }
}

//x:linkname is_set vendor/golang.org/x/sys/cpu.isSet
function is_set(hwc: uint32, value: uint32) -> boolean {
    return hwc & value != 0
}
