// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package cpu implements processor feature detection
// used by the Go standard library.

// Translated from go1.27.5 src/internal/cpu/cpu.go
module cpu

import unsafe as _

// CacheLinePad is used to pad structs to avoid false sharing.
export struct CacheLinePad {
    _pad0: [byte; CACHE_LINE_PAD_SIZE],
}

//go:linkname cache_line_size internal/cpu.CacheLineSize
// cache_line_size is the CPU's assumed cache line size.
// There is currently no runtime detection of the real cache line size
// so we use the constant per GOARCH CacheLinePadSize as an approximation.
export let cache_line_size: uintptr = CACHE_LINE_PAD_SIZE

// The booleans in X86 contain the correspondingly named cpuid feature bit.
// HasAVX and HasAVX2 are only set if the OS does support XMM and YMM registers
// in addition to the cpuid feature bit being set.
// The struct is padded to avoid false sharing.
export let mutable x86: struct { _cache_line_pad: CacheLinePad, export has_aes: boolean, export has_adx: boolean, export has_avx: boolean, export has_avxvnni: boolean, export has_avx2: boolean, export has_avx512: boolean, export has_avx512_f: boolean, export has_avx512_cd: boolean, export has_avx512_bw: boolean, export has_avx512_dq: boolean, export has_avx512_vl: boolean, export has_avx512_gfni: boolean, export has_avx512_vaes: boolean, export has_avx512_vnni: boolean, export has_avx512_vbmi: boolean, export has_avx512_vbmi2: boolean, export has_avx512_bitalg: boolean, export has_avx512_vpopcntdq: boolean, export has_avx512_vpclmulqdq: boolean, export has_bmi1: boolean, export has_bmi2: boolean, export has_erms: boolean, export has_fsrm: boolean, export has_fma: boolean, export has_gfni: boolean, export has_osxsave: boolean, export has_pclmulqdq: boolean, export has_popcnt: boolean, export has_rdtscp: boolean, export has_sha: boolean, export has_sse3: boolean, export has_ssse3: boolean, export has_sse41: boolean, export has_sse42: boolean, export has_vaes: boolean, export has_vpclmulqdq: boolean, _cache_line_pad_1: CacheLinePad }

// The booleans in ARM contain the correspondingly named cpu feature bit.
// The struct is padded to avoid false sharing.
export let mutable arm: struct { _cache_line_pad: CacheLinePad, export has_vf_pv4: boolean, export has_idiva: boolean, export has_v7_atomics: boolean, _cache_line_pad_1: CacheLinePad }

// The booleans in ARM64 contain the correspondingly named cpu feature bit.
// The struct is padded to avoid false sharing.
export let mutable arm64: struct { _cache_line_pad: CacheLinePad, export has_aes: boolean, export has_pmull: boolean, export has_sha1: boolean, export has_sha2: boolean, export has_sha512: boolean, export has_sha3: boolean, export has_crc32: boolean, export has_atomics: boolean, export has_cpuid: boolean, export has_dit: boolean, export has_sb: boolean, export is_neoverse: boolean, _cache_line_pad_1: CacheLinePad }

// The booleans in Loong64 contain the correspondingly named cpu feature bit.
// The struct is padded to avoid false sharing.
export let mutable loong64: struct { _cache_line_pad: CacheLinePad, export has_lsx: boolean, export has_lasx: boolean, export has_crc32: boolean, export has_lamcas: boolean, export has_lam_bh: boolean, export has_llacq_screl: boolean, export has_scq: boolean, export has_dbar_hints: boolean, _cache_line_pad_1: CacheLinePad }

export let mutable mips64_x: struct { _cache_line_pad: CacheLinePad, export has_msa: boolean, _cache_line_pad_1: CacheLinePad }

// For ppc64(le), it is safe to check only for ISA level starting on ISA v3.00,
// since there are no optional categories. There are some exceptions that also
// require kernel support to work (darn, scv), so there are feature bits for
// those as well. The minimum processor requirement is POWER8 (ISA 2.07).
// The struct is padded to avoid false sharing.
export let mutable ppc64: struct { _cache_line_pad: CacheLinePad, export has_darn: boolean, export has_scv: boolean, export is_power8: boolean, export is_power9: boolean, export is_power10: boolean, _cache_line_pad_1: CacheLinePad }

export let mutable s390_x: struct { _cache_line_pad: CacheLinePad, export has_zarch: boolean, export has_stfle: boolean, export has_ldisp: boolean, export has_eimm: boolean, export has_dfp: boolean, export has_etf3_eh: boolean, export has_msa: boolean, export has_aes: boolean, export has_aescbc: boolean, export has_aesctr: boolean, export has_aesgcm: boolean, export has_ghash: boolean, export has_sha1: boolean, export has_sha256: boolean, export has_sha512: boolean, export has_sha3: boolean, export has_vx: boolean, export has_vxe: boolean, export has_kdsa: boolean, export has_ecdsa: boolean, export has_eddsa: boolean, _cache_line_pad_1: CacheLinePad }

// riscv64 contains the supported CPU features and performance characteristics for riscv64
// platforms. The booleans in RISCV64, with the exception of HasFastMisaligned, indicate
// the presence of RISC-V extensions.
// The struct is padded to avoid false sharing.
export let mutable riscv64: struct { _cache_line_pad: CacheLinePad, export has_fast_misaligned: boolean, export has_v: boolean, export has_zbb: boolean, export has_zbc: boolean, export has_zvbb: boolean, export has_zvbc: boolean, export has_zvkg: boolean, export has_zvkned: boolean, export has_zvknha: boolean, export has_zvknhb: boolean, export has_zvksed: boolean, export has_zvksh: boolean, export has_zvkt: boolean, _cache_line_pad_1: CacheLinePad }

//go:linkname do_derived internal/cpu.doDerived
// doDerived, if non-nil, is called after processing GODEBUG to set "derived"
// feature flags.
let mutable do_derived: () -> unit

//go:linkname initialize internal/cpu.Initialize
// initialize examines the processor and sets the relevant variables above.
// This is called by the runtime package early in program initialization,
// before normal init functions are run. env is set by runtime if the OS supports
// cpu feature options in GODEBUG.
export function initialize(env: string) {
    doinit()
    process_options(env)
    if do_derived != nil {
        do_derived()
    }
}

// options contains the cpu debug options that can be used in GODEBUG.
// Options are arch dependent and are added by the arch specific doinit functions.
// Features that are mandatory for the specific GOARCH should not be added to options
// (e.g. SSE2 on amd64).
let mutable options: [Option]

// Option names should be lower case. e.g. avx instead of AVX.
struct Option {
    export name: string,
    export feature: &boolean,
    export specified: boolean,
    export enable: boolean,
}

//go:linkname process_options internal/cpu.processOptions
// process_options enables or disables CPU feature values based on the parsed env string.
// The env string is expected to be of the form cpu.feature1=value1,cpu.feature2=value2...
// where feature names is one of the architecture specific list stored in the
// cpu packages options variable and values are either 'on' or 'off'.
// If env contains cpu.all=off then all cpu features referenced through the options
// variable are disabled. Other feature names and values result in warning messages.
function process_options(mutable env: string) {
    label 'field:
    while env != "" {
        let mutable field = ""
        let mutable i = index_byte(env, ',')
        if i < 0 {
            (field, env) = (env, "")
        } else {
            (field, env) = (env[..<i], env[i + 1..])
        }
        if field.length() < 4 or field[..<4] != "cpu." {
            continue
        }
        i = index_byte(field, '=')
        if i < 0 {
            print("GODEBUG: no value specified for \"", field, "\"\n")
            continue
        }
        let key = field[4..<i]
        let value = field[i + 1..]
        let mutable enable: boolean = false
        when value is {
            "on" => {
                enable = true
            }
            "off" => {
                enable = false
            }
            _ => {
                print("GODEBUG: value \"", value, "\" not supported for cpu option \"", key, "\"\n")
                continue 'field
            }
        }
        if key == "all" {
            for i in 0..<options.length() {
                options[i].specified = true
                options[i].enable = enable
            }
            continue 'field
        }
        for i in 0..<options.length() {
            if options[i].name == key {
                options[i].specified = true
                options[i].enable = enable
                continue 'field
            }
        }
        print("GODEBUG: unknown cpu feature \"", key, "\"\n")
    }
    for o in options {
        if not o.specified {
            continue
        }
        if o.enable and not (*o.feature) {
            print("GODEBUG: can not enable \"", o.name, "\", missing CPU support\n")
            continue
        }
        *o.feature = o.enable
    }
}

//go:linkname index_byte internal/cpu.indexByte
// index_byte returns the index of the first instance of c in s,
// or -1 if c is not present in s.
// indexByte is semantically the same as [strings.IndexByte].
// We copy this function because "internal/cpu" should not have external dependencies.
function index_byte(s: string, c: byte) -> integer {
    {
        let mutable i = 0
        while i < s.length() {
            if s[i] == c {
                return i
            }
            i += 1
        }
    }
    return -1
}

//go:linkname x86 internal/cpu.X86
//go:linkname arm internal/cpu.ARM
//go:linkname arm64 internal/cpu.ARM64
//go:linkname loong64 internal/cpu.Loong64
//go:linkname mips64_x internal/cpu.MIPS64X
//go:linkname ppc64 internal/cpu.PPC64
//go:linkname s390_x internal/cpu.S390X
//go:linkname riscv64 internal/cpu.RISCV64
