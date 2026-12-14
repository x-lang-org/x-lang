// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.simd

// Translated from go1.27.5 src/simd/archsimd/cpu_other.go
module archsimd

import internal.cpu
import unsafe as _

export struct ARM64Features {}

//go:linkname arm64 simd/archsimd.ARM64
export let mutable arm64: ARM64Features

// ARM64Features.pmull returns whether the CPU supports the PMULL feature.
// PMULL is defined on all GOARCHes, but will only return true on
// GOARCH arm64.
export function (ARM64Features).pmull() -> boolean {
    return cpu::arm64.has_pmull
}
