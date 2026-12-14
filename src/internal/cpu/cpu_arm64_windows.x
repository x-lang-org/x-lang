// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build arm64

// Translated from go1.27.5 src/internal/cpu/cpu_arm64_windows.go
module cpu

import unsafe as _

//go:linkname os_init internal/cpu.osInit
function os_init() {
    arm64.has_cpuid = false
    arm64.has_dit = false
    arm64.is_neoverse = false
    if is_processor_feature_present(PF_ARM_V8_CRYPTO_INSTRUCTIONS_AVAILABLE) {
        arm64.has_aes = true
        arm64.has_pmull = true
        arm64.has_sha1 = true
        arm64.has_sha2 = true
    }
    arm64.has_sha3 = is_processor_feature_present(PF_ARM_SHA3_INSTRUCTIONS_AVAILABLE)
    arm64.has_crc32 = is_processor_feature_present(PF_ARM_V8_CRC32_INSTRUCTIONS_AVAILABLE)
    arm64.has_sha512 = is_processor_feature_present(PF_ARM_SHA512_INSTRUCTIONS_AVAILABLE)
    arm64.has_atomics = is_processor_feature_present(PF_ARM_V81_ATOMIC_INSTRUCTIONS_AVAILABLE)
}
