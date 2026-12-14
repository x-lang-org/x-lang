// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build arm64 && darwin && !ios

// Translated from go1.27.5 src/internal/cpu/cpu_arm64_darwin.go
module cpu

import unsafe as _

//go:linkname os_init internal/cpu.osInit
function os_init() {
    arm64.has_atomics = sysctl_enabled("hw.optional.armv8_1_atomics\x00" as [byte])
    arm64.has_crc32 = sysctl_enabled("hw.optional.armv8_crc32\x00" as [byte])
    arm64.has_sha512 = sysctl_enabled("hw.optional.armv8_2_sha512\x00" as [byte])
    arm64.has_sha3 = sysctl_enabled("hw.optional.armv8_2_sha3\x00" as [byte])
    arm64.has_dit = sysctl_enabled("hw.optional.arm.FEAT_DIT\x00" as [byte])
    arm64.has_sb = sysctl_enabled("hw.optional.arm.FEAT_SB\x00" as [byte])
    arm64.has_aes = true
    arm64.has_pmull = true
    arm64.has_sha1 = true
    arm64.has_sha2 = true
}
