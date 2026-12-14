// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build arm64 && linux

// Translated from go1.27.5 src/internal/cpu/cpu_arm64_hwcap.go
module cpu

import unsafe as _

// hw_cap may be initialized by archauxv and
// should not be changed after it was initialized.
// Other widely used packages
// access HWCap using linkname as well, most notably:
// - github.com/klauspost/cpuid/v2
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//go:linkname hw_cap internal/cpu.HWCap
export let mutable hw_cap: uint

const HWCAP_AES = 1 << 3

const HWCAP_PMULL = 1 << 4

const HWCAP_SHA1 = 1 << 5

const HWCAP_SHA2 = 1 << 6

const HWCAP_CRC32 = 1 << 7

const HWCAP_ATOMICS = 1 << 8

const HWCAP_CPUID = 1 << 11

const HWCAP_SHA3 = 1 << 17

const HWCAP_SHA512 = 1 << 21

const HWCAP_DIT = 1 << 24

const HWCAP_SB = 1 << 29

//go:linkname hwcap_init internal/cpu.hwcapInit
function hwcap_init(os: string) {
    arm64.has_aes = is_set(hw_cap, HWCAP_AES)
    arm64.has_pmull = is_set(hw_cap, HWCAP_PMULL)
    arm64.has_sha1 = is_set(hw_cap, HWCAP_SHA1)
    arm64.has_sha2 = is_set(hw_cap, HWCAP_SHA2)
    arm64.has_sha3 = is_set(hw_cap, HWCAP_SHA3)
    arm64.has_crc32 = is_set(hw_cap, HWCAP_CRC32)
    arm64.has_cpuid = is_set(hw_cap, HWCAP_CPUID)
    arm64.has_sha512 = is_set(hw_cap, HWCAP_SHA512)
    arm64.has_dit = is_set(hw_cap, HWCAP_DIT)
    arm64.has_sb = is_set(hw_cap, HWCAP_SB)
    arm64.has_atomics = is_set(hw_cap, HWCAP_ATOMICS) and os != "android"
    if arm64.has_cpuid {
        let midr = get_midr()
        let part_num = ((midr >> 4) & 0xfff) as uint16
        let implementer = ((midr >> 24) & 0xff) as byte
        if implementer == 'A' {
            when part_num is {
                0xd0c | 0xd40 | 0xd49 | 0xd4f | 0xd8e | 0xd84 | 0xd83 => {
                    arm64.is_neoverse = true
                }
            }
        }
    }
}

//go:linkname is_set internal/cpu.isSet
function is_set(hwc: uint, value: uint) -> boolean {
    return hwc & value != 0
}
