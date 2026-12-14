// compile
// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 57955: ARM assembler fails to handle certain cases.

// X 0.0.1 — test/fixedbugs/issue57955.x
module main

function main() {
    decode<int16>(nil)
    decode<uint16>(nil)
    decode<float>(nil)
}

export function decode_int16(b: [byte]) -> (int16, integer) {
    return (0, 0)
}

export function decode_uint16(b: [byte]) -> (uint16, integer) {
    return (0, 0)
}

export function decode_float64(b: [byte]) -> (float, integer) {
    return (0, 0)
}

export function decode<T>(b: [byte]) -> (T, integer) {
    when (*(&T::zero())) as any is {
        int16 => {
            let (v, n) = decode_int16(b)
            return (assert_as<T>(v as any), n)
        }
        uint16 => {
            let (v, n) = decode_uint16(b)
            return (assert_as<T>(v as any), n)
        }
        float => {
            let (v, n) = decode_float64(b)
            return (assert_as<T>(v as any), n)
        }
        _ => {
            panic("")
        }
    }
}
