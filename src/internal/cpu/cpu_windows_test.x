// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/cpu/cpu_windows_test.go
module cpu_test

import internal.cpu
import internal.syscall.windows
import runtime
import testing
import unsafe as _

//go:linkname test_arm64_windows_features internal/cpu.TestARM64WindowsFeatures
export function test_arm64_windows_features(mutable t: &testing::T) {
    if runtime::GOARCH != "amd64" {
        return
    }
    if cpu::arm64.has_cpuid {
        t.fatal("HasCPUID expected false, got true")
    }
    if cpu::arm64.has_dit {
        t.fatal("HasDIT expected false, got true")
    }
    if cpu::arm64.is_neoverse {
        t.fatal("IsNeoverse expected false, got true")
    }
    {
        let got = cpu::arm64.has_aes
        let want = windows::is_processor_feature_present(windows::PF_ARM_V8_CRYPTO_INSTRUCTIONS_AVAILABLE)
        if got != want {
            t.fatalf("HasAES expected %v, got %v", want, got)
        }
    }
    {
        let got = cpu::arm64.has_pmull
        let want = windows::is_processor_feature_present(windows::PF_ARM_V8_CRYPTO_INSTRUCTIONS_AVAILABLE)
        if got != want {
            t.fatalf("HasPMULL expected %v, got %v", want, got)
        }
    }
    {
        let got = cpu::arm64.has_sha1
        let want = windows::is_processor_feature_present(windows::PF_ARM_V8_CRYPTO_INSTRUCTIONS_AVAILABLE)
        if got != want {
            t.fatalf("HasSHA1 expected %v, got %v", want, got)
        }
    }
    {
        let got = cpu::arm64.has_sha2
        let want = windows::is_processor_feature_present(windows::PF_ARM_V8_CRYPTO_INSTRUCTIONS_AVAILABLE)
        if got != want {
            t.fatalf("HasSHA2 expected %v, got %v", want, got)
        }
    }
    {
        let got = cpu::arm64.has_sha3
        let want = windows::is_processor_feature_present(windows::PF_ARM_SHA3_INSTRUCTIONS_AVAILABLE)
        if got != want {
            t.fatalf("HasSHA3 expected %v, got %v", want, got)
        }
    }
    {
        let got = cpu::arm64.has_crc32
        let want = windows::is_processor_feature_present(windows::PF_ARM_V8_CRC32_INSTRUCTIONS_AVAILABLE)
        if got != want {
            t.fatalf("HasCRC32 expected %v, got %v", want, got)
        }
    }
    {
        let got = cpu::arm64.has_sha512
        let want = windows::is_processor_feature_present(windows::PF_ARM_SHA512_INSTRUCTIONS_AVAILABLE)
        if got != want {
            t.fatalf("HasSHA512 expected %v, got %v", want, got)
        }
    }
    {
        let got = cpu::arm64.has_atomics
        let want = windows::is_processor_feature_present(windows::PF_ARM_V81_ATOMIC_INSTRUCTIONS_AVAILABLE)
        if got != want {
            t.fatalf("HasATOMICS expected %v, got %v", want, got)
        }
    }
}
