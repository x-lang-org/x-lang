// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package cpu implements processor feature detection for
// various CPU architectures.

// Translated from go1.27.5 src/vendor/golang.org/x/sys/cpu/cpu.go
module cpu

import os
import strings
import unsafe as _

//go:linkname initialized golang.org/x/sys/cpu.Initialized
// initialized reports whether the CPU features were initialized.
// For some GOOS/GOARCH combinations initialization of the CPU features depends
// on reading an operating specific file, e.g. /proc/self/auxv on linux/arm
// Initialized will report false if reading the file fails.
export let mutable initialized: boolean

// CacheLinePad is used to pad structs to avoid false sharing.
export struct CacheLinePad {
    _pad0: [byte; CACHE_LINE_SIZE],
}

//go:linkname x86 golang.org/x/sys/cpu.X86
// x86 contains the supported CPU features of the
// current X86/AMD64 platform. If the current platform
// is not X86/AMD64 then all feature flags are false.
// X86 is padded to avoid false sharing. Further the HasAVX
// and HasAVX2 are only set if the OS supports XMM and YMM
// registers in addition to the CPUID feature bit being set.
export let mutable x86: struct { _cache_line_pad: CacheLinePad, export has_aes: boolean, export has_adx: boolean, export has_avx: boolean, export has_avx2: boolean, export has_avx512: boolean, export has_avx512_f: boolean, export has_avx512_cd: boolean, export has_avx512_er: boolean, export has_avx512_pf: boolean, export has_avx512_vl: boolean, export has_avx512_bw: boolean, export has_avx512_dq: boolean, export has_avx512_ifma: boolean, export has_avx512_vbmi: boolean, export has_avx5124_vnniw: boolean, export has_avx5124_fmaps: boolean, export has_avx512_vpopcntdq: boolean, export has_avx512_vpclmulqdq: boolean, export has_avx512_vnni: boolean, export has_avx512_gfni: boolean, export has_avx512_vaes: boolean, export has_avx512_vbmi2: boolean, export has_avx512_bitalg: boolean, export has_avx512_bf16: boolean, export has_amx_tile: boolean, export has_amx_int8: boolean, export has_amxbf16: boolean, export has_bmi1: boolean, export has_bmi2: boolean, export has_cx16: boolean, export has_erms: boolean, export has_fma: boolean, export has_osxsave: boolean, export has_pclmulqdq: boolean, export has_popcnt: boolean, export has_rdrand: boolean, export has_rdseed: boolean, export has_sse2: boolean, export has_sse3: boolean, export has_ssse3: boolean, export has_sse41: boolean, export has_sse42: boolean, export has_avxifma: boolean, export has_avxvnni: boolean, export has_avxvnni_int8: boolean, _cache_line_pad_1: CacheLinePad }

//go:linkname arm64 golang.org/x/sys/cpu.ARM64
// arm64 contains the supported CPU features of the
// current ARMv8(aarch64) platform. If the current platform
// is not arm64 then all feature flags are false.
export let mutable arm64: struct { _cache_line_pad: CacheLinePad, export has_fp: boolean, export has_asimd: boolean, export has_evtstrm: boolean, export has_aes: boolean, export has_pmull: boolean, export has_sha1: boolean, export has_sha2: boolean, export has_crc32: boolean, export has_atomics: boolean, export has_fphp: boolean, export has_asimdhp: boolean, export has_cpuid: boolean, export has_asimdrdm: boolean, export has_jscvt: boolean, export has_fcma: boolean, export has_lrcpc: boolean, export has_dcpop: boolean, export has_sha3: boolean, export has_sm3: boolean, export has_sm4: boolean, export has_asimddp: boolean, export has_sha512: boolean, export has_sve: boolean, export has_sve2: boolean, export has_asimdfhm: boolean, export has_dit: boolean, export has_i8_mm: boolean, _cache_line_pad_1: CacheLinePad }

//go:linkname arm golang.org/x/sys/cpu.ARM
// arm contains the supported CPU features of the current ARM (32-bit) platform.
// All feature flags are false if:
// 1. the current platform is not arm, or
// 2. the current operating system is not Linux.
export let mutable arm: struct { _cache_line_pad: CacheLinePad, export has_swp: boolean, export has_half: boolean, export has_thumb: boolean, export has26_bit: boolean, export has_fastmul: boolean, export has_fpa: boolean, export has_vfp: boolean, export has_edsp: boolean, export has_java: boolean, export has_iwmmxt: boolean, export has_crunch: boolean, export has_thumbee: boolean, export has_neon: boolean, export has_vf_pv3: boolean, export has_vf_pv3_d16: boolean, export has_tls: boolean, export has_vf_pv4: boolean, export has_idiva: boolean, export has_idivt: boolean, export has_vfpd32: boolean, export has_lpae: boolean, export has_evtstrm: boolean, export has_aes: boolean, export has_pmull: boolean, export has_sha1: boolean, export has_sha2: boolean, export has_crc32: boolean, _cache_line_pad_1: CacheLinePad }

//go:linkname loong64 golang.org/x/sys/cpu.Loong64
// The booleans in Loong64 contain the correspondingly named cpu feature bit.
// The struct is padded to avoid false sharing.
export let mutable loong64: struct { _cache_line_pad: CacheLinePad, export has_lsx: boolean, export has_lasx: boolean, export has_crc32: boolean, export has_lamcas: boolean, export has_lam_bh: boolean, export has_llacq_screl: boolean, export has_scq: boolean, export has_dbar_hints: boolean, _cache_line_pad_1: CacheLinePad }

//go:linkname mips64_x golang.org/x/sys/cpu.MIPS64X
// mips64_x contains the supported CPU features of the current mips64/mips64le
// platforms. If the current platform is not mips64/mips64le or the current
// operating system is not Linux then all feature flags are false.
export let mutable mips64_x: struct { _cache_line_pad: CacheLinePad, export has_msa: boolean, _cache_line_pad_1: CacheLinePad }

//go:linkname ppc64 golang.org/x/sys/cpu.PPC64
// ppc64 contains the supported CPU features of the current ppc64/ppc64le platforms.
// If the current platform is not ppc64/ppc64le then all feature flags are false.
// For ppc64/ppc64le, it is safe to check only for ISA level starting on ISA v3.00,
// since there are no optional categories. There are some exceptions that also
// require kernel support to work (DARN, SCV), so there are feature bits for
// those as well. The struct is padded to avoid false sharing.
export let mutable ppc64: struct { _cache_line_pad: CacheLinePad, export has_darn: boolean, export has_scv: boolean, export is_power8: boolean, export is_power9: boolean, _cache_line_pad_1: CacheLinePad }

//go:linkname s390_x golang.org/x/sys/cpu.S390X
// s390_x contains the supported CPU features of the current IBM Z
// (s390x) platform. If the current platform is not IBM Z then all
// feature flags are false.
// S390X is padded to avoid false sharing. Further HasVX is only set
// if the OS supports vector registers in addition to the STFLE
// feature bit being set.
export let mutable s390_x: struct { _cache_line_pad: CacheLinePad, export has_zarch: boolean, export has_stfle: boolean, export has_ldisp: boolean, export has_eimm: boolean, export has_dfp: boolean, export has_etf3_eh: boolean, export has_msa: boolean, export has_aes: boolean, export has_aescbc: boolean, export has_aesctr: boolean, export has_aesgcm: boolean, export has_ghash: boolean, export has_sha1: boolean, export has_sha256: boolean, export has_sha512: boolean, export has_sha3: boolean, export has_vx: boolean, export has_vxe: boolean, _cache_line_pad_1: CacheLinePad }

//go:linkname riscv64 golang.org/x/sys/cpu.RISCV64
// riscv64 contains the supported CPU features and performance characteristics for riscv64
// platforms. The booleans in RISCV64, with the exception of HasFastMisaligned, indicate
// the presence of RISC-V extensions.
// It is safe to assume that all the RV64G extensions are supported and so they are omitted from
// this structure. As riscv64 Go programs require at least RV64G, the code that populates
// this structure cannot run successfully if some of the RV64G extensions are missing.
// The struct is padded to avoid false sharing.
export let mutable riscv64: struct { _cache_line_pad: CacheLinePad, export has_fast_misaligned: boolean, export has_c: boolean, export has_v: boolean, export has_zba: boolean, export has_zbb: boolean, export has_zbs: boolean, export has_zbc: boolean, export has_zvbb: boolean, export has_zvbc: boolean, export has_zvkb: boolean, export has_zvkt: boolean, export has_zvkg: boolean, export has_zvkn: boolean, export has_zvknc: boolean, export has_zvkng: boolean, export has_zvks: boolean, export has_zvksc: boolean, export has_zvksg: boolean, _cache_line_pad_1: CacheLinePad }

function init() {
    arch_init()
    init_options()
    process_options()
}

// options contains the cpu debug options that can be used in GODEBUG.
// Options are arch dependent and are added by the arch specific initOptions functions.
// Features that are mandatory for the specific GOARCH should have the Required field set
// (e.g. SSE2 on amd64).
let mutable options: [Option]

// Option names should be lower case. e.g. avx instead of AVX.
struct Option {
    export name: string,
    export feature: &boolean,
    export specified: boolean,
    export enable: boolean,
    export required: boolean,
}

//go:linkname process_options golang.org/x/sys/cpu.processOptions
function process_options() {
    let mutable env = os::getenv("GODEBUG")
    label 'field:
    while env != "" {
        let mutable field = ""
        let mutable i = strings::index_byte(env, ',')
        if i < 0 {
            (field, env) = (env, "")
        } else {
            (field, env) = (env[..<i], env[i + 1..])
        }
        if field.length() < 4 or field[..<4] != "cpu." {
            continue
        }
        i = strings::index_byte(field, '=')
        if i < 0 {
            print("GODEBUG sys/cpu: no value specified for \"", field, "\"\n")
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
                print("GODEBUG sys/cpu: value \"", value, "\" not supported for cpu option \"", key, "\"\n")
                continue 'field
            }
        }
        if key == "all" {
            for i in 0..<options.length() {
                options[i].specified = true
                options[i].enable = enable or options[i].required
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
        print("GODEBUG sys/cpu: unknown cpu feature \"", key, "\"\n")
    }
    for o in options {
        if not o.specified {
            continue
        }
        if o.enable and not (*o.feature) {
            print("GODEBUG sys/cpu: can not enable \"", o.name, "\", missing CPU support\n")
            continue
        }
        if not o.enable and o.required {
            print("GODEBUG sys/cpu: can not disable \"", o.name, "\", required CPU feature\n")
            continue
        }
        *o.feature = o.enable
    }
}
