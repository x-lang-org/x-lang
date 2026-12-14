// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.simd && (amd64 || arm64 || wasm)

// Translated from go1.27.5 src/simd/midway_common.go
module simd

import fmt
import internal.godebug
import strconv
import unsafe as _

let mutable simd = godebug::new("#simd")

//go:linkname max_vector_size simd.maxVectorSize
let mutable max_vector_size: integer

//go:linkname emulated_inner simd.emulated
let mutable emulated_inner = false

//go:linkname hw_clmul simd.hwClmul
let mutable hw_clmul = true

function init() {
    let (actual_max, all_feature_size) = arch_max_vector_size()
    let mutable gosimd = simd.value()
    let mutable explicit_request = false
    if actual_max == 0 {
        max_vector_size = 128
        emulated_inner = true
        hw_clmul = false
        return
    }
    max_vector_size = actual_max
    if gosimd.length() > 0 and gosimd[0] == '+' {
        hw_clmul = all_feature_size < actual_max
        gosimd = gosimd[1..]
        explicit_request = true
    } else if all_feature_size < actual_max {
        if all_feature_size > 0 {
            max_vector_size = all_feature_size
            hw_clmul = true
            emulated_inner = false
        } else {
            max_vector_size = 128
            hw_clmul = false
            emulated_inner = true
        }
    }
    if gosimd == "" {
        return
    }
    let (val, err) = strconv::atoi(gosimd)
    if err != nil {
        panic(fmt::errorf("Could not parse GODEBUG=gosimd='%s' as a decimal number, %v", gosimd, err))
    }
    if val > actual_max {
        panic(fmt::errorf("Requested GODEBUG=gosimd=%d is larger than the simd length (%d) supported on this cpu ", val, actual_max))
    }
    if not explicit_request and val > all_feature_size {
        panic(fmt::errorf("Requested GODEBUG=gosimd=%d is larger than the simd length required for expected features (%d) on this cpu. GODEBUG=gosimd='+%d' will skip this check.", val, all_feature_size, val))
    }
    if val < 0 {
        panic(fmt::errorf("Requested GODEBUG=gosimd=%d is negative", val))
    }
    if val == 0 {
        max_vector_size = 128
        hw_clmul = false
        emulated_inner = true
        return
    }
    hw_clmul = all_feature_size >= val
    max_vector_size = val
    emulated_inner = false
    return
}

//go:linkname vector_bit_size simd.VectorBitSize
// vector_bit_size returns the bit length of the longest vector available
// on the current hardware.  It can be artificially reduced by setting
// GODEBUG=simd=<smaller size> environment variable before running a program.
export function vector_bit_size() -> integer {
    return max_vector_size
}

//go:linkname emulated simd.Emulated
// emulated returns whether simd operations are emulated or
// running on actual vector hardware.
export function emulated() -> boolean {
    return emulated_inner
}

//go:linkname has_hardware_carryless_multiply simd.HasHardwareCarrylessMultiply
// has_hardware_carryless_multiply returns whether this platform
// as a hardware-implemented version of carryless multiply.
// With default GODEBUG=simd settings, if this is false,
// it is emulated and merely slow, but with non-default settings
// this can indicate the possibility of a missing instruction
// that will fail ("SIGILL") if it is executed.
export function has_hardware_carryless_multiply() -> boolean {
    return hw_clmul and ARCH_HAS_HW_CLMUL
}
