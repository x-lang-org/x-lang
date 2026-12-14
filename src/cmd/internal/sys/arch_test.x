// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/internal/sys/arch_test.go
module sys

import testing

export function test_arch_in_family(mutable t: &testing::T) {
    {
        let got = arch_ppc64_le.in_family(AMD64)
        let want = false
        if got != want {
            t.common.errorf("Got ArchPPC64LE.InFamily(AMD64) = %v, want %v", got, want)
        }
    }
    {
        let got = arch_ppc64_le.in_family(PPC64)
        let want = true
        if got != want {
            t.common.errorf("Got ArchPPC64LE.InFamily(PPC64) = %v, want %v", got, want)
        }
    }
    {
        let got = arch_ppc64_le.in_family(AMD64, RISCV64)
        let want = false
        if got != want {
            t.common.errorf("Got ArchPPC64LE.InFamily(AMD64, RISCV64) = %v, want %v", got, want)
        }
    }
    {
        let got = arch_ppc64_le.in_family(AMD64, PPC64)
        let want = true
        if got != want {
            t.common.errorf("Got ArchPPC64LE.InFamily(AMD64, PPC64) = %v, want %v", got, want)
        }
    }
}
