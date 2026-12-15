// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build 386 || amd64

// X 0.0.1 — src/internal/cpu/cpu_x86.x
module cpu

import unsafe as _

export const CACHE_LINE_PAD_SIZE = 64

// cpuid is implemented in cpu_x86.s.
extern function cpuid(eax_arg: uint32, ecx_arg: uint32) -> (uint32, uint32, uint32, uint32)

// xgetbv with ecx = 0 is implemented in cpu_x86.s.
extern function xgetbv() -> (uint32, uint32)

//x:linkname get_goamd64level_inner internal/cpu.getGOAMD64level
// get_goamd64level_inner is implemented in cpu_x86.s. Returns number in [1,4].
extern function get_goamd64level_inner() -> int32

// eax bits
const CPUID_AVXVNNI = 1 << 4

// ecx bits
const CPUID_SSE3 = 1 << 0

const CPUID_PCLMULQDQ = 1 << 1

const CPUID_AVX512_VBMI = 1 << 1

const CPUID_AVX512_VBMI2 = 1 << 6

const CPUID_SSSE3 = 1 << 9

const CPUID_AVX512_GFNI = 1 << 8

const CPUID_VAES = 1 << 9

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
const CPUID_AVX512_VBMI_inner = 1 << 1

const CPUID_AVX512_VBMI2_inner = 1 << 6

const CPUID_GFNI = 1 << 8

const CPUID_VPCLMULQDQ = 1 << 10

const CPUID_AVX512_VPCLMULQDQ = 1 << 10

const CPUID_AVX512_BITALG_inner = 1 << 12

// edx bits
const CPUID_FSRM = 1 << 4

// edx bits for CPUID 0x80000001
const CPUID_RDTSCP = 1 << 27

//x:linkname max_extended_function_information internal/cpu.maxExtendedFunctionInformation
let mutable max_extended_function_information: uint32

function doinit() {
    options_inner = [
        Option { name: "adx", feature: &x86.has_adx },
        Option { name: "aes", feature: &x86.has_aes },
        Option { name: "erms", feature: &x86.has_erms },
        Option { name: "fsrm", feature: &x86.has_fsrm },
        Option { name: "pclmulqdq", feature: &x86.has_pclmulqdq },
        Option { name: "rdtscp", feature: &x86.has_rdtscp },
        Option { name: "sha", feature: &x86.has_sha },
        Option { name: "vpclmulqdq", feature: &x86.has_avx512_vpclmulqdq }
    ]
    let level = get_goamd64level_inner()
    if level < 2 {
        options_inner = options_inner.appending_all([
            Option { name: "popcnt", feature: &x86.has_popcnt },
            Option { name: "sse3", feature: &x86.has_sse3 },
            Option { name: "sse41", feature: &x86.has_sse41 },
            Option { name: "sse42", feature: &x86.has_sse42 },
            Option { name: "ssse3", feature: &x86.has_ssse3 }
        ])
    }
    if level < 3 {
        options_inner = options_inner.appending_all([
            Option { name: "avx", feature: &x86.has_avx },
            Option { name: "avx2", feature: &x86.has_avx2 },
            Option { name: "bmi1", feature: &x86.has_bmi1 },
            Option { name: "bmi2", feature: &x86.has_bmi2 },
            Option { name: "fma", feature: &x86.has_fma }
        ])
    }
    if level < 4 {
        options_inner = options_inner.appending_all([
            Option { name: "avx512f", feature: &x86.has_avx512_f },
            Option { name: "avx512cd", feature: &x86.has_avx512_cd },
            Option { name: "avx512bw", feature: &x86.has_avx512_bw },
            Option { name: "avx512dq", feature: &x86.has_avx512_dq },
            Option { name: "avx512vl", feature: &x86.has_avx512_vl }
        ])
    }
    let (max_id, _, _, _) = cpuid(0, 0)
    if max_id < 1 {
        os_init()
        return
    }
    (max_extended_function_information, _, _, _) = cpuid(0x80000000, 0)
    let (_, _, ecx1, _) = cpuid(1, 0)
    x86.has_sse3 = is_set(ecx1, CPUID_SSE3)
    x86.has_pclmulqdq = is_set(ecx1, CPUID_PCLMULQDQ)
    x86.has_ssse3 = is_set(ecx1, CPUID_SSSE3)
    x86.has_sse41 = is_set(ecx1, CPUID_SSE41)
    x86.has_sse42 = is_set(ecx1, CPUID_SSE42)
    x86.has_popcnt = is_set(ecx1, CPUID_POPCNT)
    x86.has_aes = is_set(ecx1, CPUID_AES)
    x86.has_osxsave = is_set(ecx1, CPUID_OSXSAVE)
    let mutable os_supports_avx = false
    let mutable os_supports_avx512 = false
    if x86.has_osxsave {
        let (eax, _) = xgetbv()
        os_supports_avx = is_set(eax, 1 << 1) and is_set(eax, 1 << 2)
        os_supports_avx512 = os_supports_avx and is_set(eax, 1 << 5) and is_set(eax, 1 << 6) and is_set(eax, 1 << 7)
    }
    x86.has_avx = is_set(ecx1, CPUID_AVX) and os_supports_avx
    x86.has_fma = is_set(ecx1, CPUID_FMA) and x86.has_avx and x86.has_osxsave
    if max_id < 7 {
        os_init()
        return
    }
    let (eax7, ebx7, ecx7, edx7) = cpuid(7, 0)
    x86.has_bmi1 = is_set(ebx7, CPUID_BMI1)
    x86.has_avx2 = is_set(ebx7, CPUID_AVX2) and os_supports_avx
    x86.has_bmi2 = is_set(ebx7, CPUID_BMI2)
    x86.has_erms = is_set(ebx7, CPUID_ERMS)
    x86.has_adx = is_set(ebx7, CPUID_ADX)
    x86.has_sha = is_set(ebx7, CPUID_SHA)
    x86.has_vaes = is_set(ecx7, CPUID_VAES) and x86.has_avx
    x86.has_vpclmulqdq = is_set(ecx7, CPUID_VPCLMULQDQ)
    x86.has_avx512_f = is_set(ebx7, CPUID_AVX512_F) and os_supports_avx512
    if x86.has_avx512_f {
        x86.has_avx512_cd = is_set(ebx7, CPUID_AVX512_CD)
        x86.has_avx512_bw = is_set(ebx7, CPUID_AVX512_BW)
        x86.has_avx512_dq = is_set(ebx7, CPUID_AVX512_DQ)
        x86.has_avx512_vl = is_set(ebx7, CPUID_AVX512_VL)
        x86.has_avx512_gfni = is_set(ecx7, CPUID_AVX512_GFNI)
        x86.has_avx512_bitalg = is_set(ecx7, CPUID_AVX512_BITALG)
        x86.has_avx512_vpopcntdq = is_set(ecx7, CPUID_AVX512_VPOPCNTDQ)
        x86.has_avx512_vbmi = is_set(ecx7, CPUID_AVX512_VBMI)
        x86.has_avx512_vbmi2 = is_set(ecx7, CPUID_AVX512_VBMI2)
        x86.has_avx512_vaes = is_set(ecx7, CPUID_VAES) and x86.has_aes and is_set(ebx7, CPUID_AVX512_VL)
        x86.has_avx512_vnni = is_set(ecx7, CPUID_AVX512_VNNI)
        x86.has_avx512_vpclmulqdq = is_set(ecx7, CPUID_AVX512_VPCLMULQDQ)
        x86.has_avx512_vbmi = is_set(ecx7, CPUID_AVX512_VBMI_inner)
        x86.has_avx512_vbmi2 = is_set(ecx7, CPUID_AVX512_VBMI2_inner)
        x86.has_gfni = is_set(ecx7, CPUID_GFNI)
        x86.has_avx512_bitalg = is_set(ecx7, CPUID_AVX512_BITALG_inner)
    }
    x86.has_fsrm = is_set(edx7, CPUID_FSRM)
    let mutable max_extended_information: uint32 = 0
    (max_extended_information, _, _, _) = cpuid(0x80000000, 0)
    if max_extended_information < 0x80000001 {
        os_init()
        return
    }
    let (_, _, _, edx_ext1) = cpuid(0x80000001, 0)
    x86.has_rdtscp = is_set(edx_ext1, CPUID_RDTSCP)
    do_derived = function() {
        x86.has_avx512 = x86.has_avx512_f and x86.has_avx512_cd and x86.has_avx512_bw and x86.has_avx512_dq and x86.has_avx512_vl
    }
    if eax7 >= 1 {
        let (eax71, _, _, _) = cpuid(7, 1)
        if x86.has_avx {
            x86.has_avxvnni = is_set(eax71, CPUID_AVXVNNI)
        }
    }
    os_init()
}

//x:linkname is_set internal/cpu.isSet
function is_set(hwc: uint32, value: uint32) -> boolean {
    return hwc & value != 0
}

//x:linkname name internal/cpu.Name
// name returns the CPU name given by the vendor.
// If the CPU name can not be determined an
// empty string is returned.
export function name() -> string {
    if max_extended_function_information < 0x80000004 {
        return ""
    }
    let mutable data = ([byte])::with_capacity(3 * 4 * 4)
    let mutable eax: uint32 = 0
    let mutable ebx: uint32 = 0
    let mutable ecx: uint32 = 0
    let mutable edx: uint32 = 0
    (eax, ebx, ecx, edx) = cpuid(0x80000002, 0)
    data = append_bytes(data, eax, ebx, ecx, edx)
    (eax, ebx, ecx, edx) = cpuid(0x80000003, 0)
    data = append_bytes(data, eax, ebx, ecx, edx)
    (eax, ebx, ecx, edx) = cpuid(0x80000004, 0)
    data = append_bytes(data, eax, ebx, ecx, edx)
    while data.length() > 0 and data[0] == ' ' {
        data = data[1..]
    }
    for (i, c) in data {
        if c == '\x00' {
            data = data[..<i]
            break
        }
    }
    return data as string
}

//x:linkname append_bytes internal/cpu.appendBytes
function append_bytes(mutable b: [byte], args: [uint32]...) -> [byte] {
    for arg in args {
        b = b.appending_all([(arg >> 0) as byte, (arg >> 8) as byte, (arg >> 16) as byte, (arg >> 24) as byte])
    }
    return b
}
