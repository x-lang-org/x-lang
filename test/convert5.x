// run -gcflags=-d=converthash=qy
// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !wasm && !386 && !arm && !mips && !mipsle
// TODO fix this to work for wasm and 32-bit architectures.
// Doing more than this, however, expands the change.

// X 0.0.1 — test/convert5.x
module main

import fmt
import runtime

//x:noinline
function id<T>(x: T) -> T {
    return x
}

//x:noinline
function want<T: Comparable>(name: string, x: T, y: T) {
    if x != y {
        let (_, _, line, _) = runtime::caller(1)
        fmt::println("FAIL at line", line, "var =", name, "got =", x, "want =", y)
    }
}

//x:noinline
function log<T: Comparable>(name: string, x: T) {
    fmt::println(name, x)
}

// pX = max positive signed X bit
// nX = min negative signed X bit
// uX = max unsigned X bit
// tX = two to the X
const P32 = 2147483647

const N32 = -2147483648

const U32 = 4294967295

const P64 = 9223372036854775807

const N64 = -9223372036854775808

const U64 = 18446744073709551615

const T44 = 1 << 44

function main() {
    let one = 1.0
    let minus1_32 = id((-1.0) as float32)
    let minus1_64 = id((-1.0) as float)
    let p32_plus4k_plus1 = id((P32 + 4096 + 1) as float32)
    let p64_plus4k_plus1 = id((P64 + 4096 + 1) as float)
    let n32_minus4k = id((N32 - 4096) as float32)
    let n64_minus4k = id((N64 - 4096) as float)
    let inf_32 = id((one / 0) as float32)
    let inf_64 = id((one / 0) as float)
    let ninf_32 = id((-one / 0) as float32)
    let ninf_64 = id((-one / 0) as float)
    let int32_tests: [struct { name: string, input: any, expected: int32 }] = [
        struct { name: string, input: any, expected: int32 } { name: "minus1_32", input: minus1_32, expected: -1 },
        struct { name: string, input: any, expected: int32 } { name: "minus1_64", input: minus1_64, expected: -1 },
        struct { name: string, input: any, expected: int32 } { name: "p32_plus4k_plus1", input: p32_plus4k_plus1, expected: P32 },
        struct { name: string, input: any, expected: int32 } { name: "p64_plus4k_plus1", input: p64_plus4k_plus1, expected: P32 },
        struct { name: string, input: any, expected: int32 } { name: "n32_minus4k", input: n32_minus4k, expected: N32 },
        struct { name: string, input: any, expected: int32 } { name: "n64_minus4k", input: n64_minus4k, expected: N32 },
        struct { name: string, input: any, expected: int32 } { name: "inf_32", input: inf_32, expected: P32 },
        struct { name: string, input: any, expected: int32 } { name: "inf_64", input: inf_64, expected: P32 },
        struct { name: string, input: any, expected: int32 } { name: "ninf_32", input: ninf_32, expected: N32 },
        struct { name: string, input: any, expected: int32 } { name: "ninf_64", input: ninf_64, expected: N32 }
    ]
    for test in int32_tests {
        let mutable converted: int32 = 0
        when test.input is {
            float32 as v => {
                converted = v as int32
            }
            float as v => {
                converted = v as int32
            }
        }
        want(test.name, converted, test.expected)
    }
    let int64_tests: [struct { name: string, input: any, expected: int64 }] = [
        struct { name: string, input: any, expected: int64 } { name: "minus1_32", input: minus1_32, expected: -1 },
        struct { name: string, input: any, expected: int64 } { name: "minus1_64", input: minus1_64, expected: -1 },
        struct { name: string, input: any, expected: int64 } { name: "p32_plus4k_plus1", input: p32_plus4k_plus1, expected: P32 + 4096 + 1 },
        struct { name: string, input: any, expected: int64 } { name: "p64_plus4k_plus1", input: p64_plus4k_plus1, expected: P64 },
        struct { name: string, input: any, expected: int64 } { name: "n32_minus4k", input: n32_minus4k, expected: N32 - 4096 },
        struct { name: string, input: any, expected: int64 } { name: "n64_minus4k", input: n64_minus4k, expected: N64 },
        struct { name: string, input: any, expected: int64 } { name: "inf_32", input: inf_32, expected: P64 },
        struct { name: string, input: any, expected: int64 } { name: "inf_64", input: inf_64, expected: P64 },
        struct { name: string, input: any, expected: int64 } { name: "ninf_32", input: ninf_32, expected: N64 },
        struct { name: string, input: any, expected: int64 } { name: "ninf_64", input: ninf_64, expected: N64 }
    ]
    for test in int64_tests {
        let mutable converted: int64 = 0
        when test.input is {
            float32 as v => {
                converted = v as int64
            }
            float as v => {
                converted = v as int64
            }
        }
        want(test.name, converted, test.expected)
    }
    let uint32_tests: [struct { name: string, input: any, expected: uint32 }] = [
        struct { name: string, input: any, expected: uint32 } { name: "minus1_32", input: minus1_32, expected: 0 },
        struct { name: string, input: any, expected: uint32 } { name: "minus1_64", input: minus1_64, expected: 0 },
        struct { name: string, input: any, expected: uint32 } { name: "p32_plus4k_plus1", input: p32_plus4k_plus1, expected: P32 + 4096 + 1 },
        struct { name: string, input: any, expected: uint32 } { name: "p64_plus4k_plus1", input: p64_plus4k_plus1, expected: U32 },
        struct { name: string, input: any, expected: uint32 } { name: "n32_minus4k", input: n32_minus4k, expected: 0 },
        struct { name: string, input: any, expected: uint32 } { name: "n64_minus4k", input: n64_minus4k, expected: 0 },
        struct { name: string, input: any, expected: uint32 } { name: "inf_32", input: inf_32, expected: U32 },
        struct { name: string, input: any, expected: uint32 } { name: "inf_64", input: inf_64, expected: U32 },
        struct { name: string, input: any, expected: uint32 } { name: "ninf_32", input: ninf_32, expected: 0 },
        struct { name: string, input: any, expected: uint32 } { name: "ninf_64", input: ninf_64, expected: 0 }
    ]
    for test in uint32_tests {
        let mutable converted: uint32 = 0
        when test.input is {
            float32 as v => {
                converted = v as uint32
            }
            float as v => {
                converted = v as uint32
            }
        }
        want(test.name, converted, test.expected)
    }
    let u64_plus4k_plus1_64 = id((U64 + 4096 + 1) as float)
    let u64_plust44_plus1_32 = id((U64 + T44 + 1) as float32)
    let uint64_tests: [struct { name: string, input: any, expected: uint64 }] = [
        struct { name: string, input: any, expected: uint64 } { name: "minus1_32", input: minus1_32, expected: 0 },
        struct { name: string, input: any, expected: uint64 } { name: "minus1_64", input: minus1_64, expected: 0 },
        struct { name: string, input: any, expected: uint64 } { name: "p32_plus4k_plus1", input: p32_plus4k_plus1, expected: P32 + 4096 + 1 },
        struct { name: string, input: any, expected: uint64 } { name: "p64_plus4k_plus1", input: p64_plus4k_plus1, expected: P64 + 4096 + 1 },
        struct { name: string, input: any, expected: uint64 } { name: "n32_minus4k", input: n32_minus4k, expected: 0 },
        struct { name: string, input: any, expected: uint64 } { name: "n64_minus4k", input: n64_minus4k, expected: 0 },
        struct { name: string, input: any, expected: uint64 } { name: "inf_32", input: inf_32, expected: U64 },
        struct { name: string, input: any, expected: uint64 } { name: "inf_64", input: inf_64, expected: U64 },
        struct { name: string, input: any, expected: uint64 } { name: "ninf_32", input: ninf_32, expected: 0 },
        struct { name: string, input: any, expected: uint64 } { name: "ninf_64", input: ninf_64, expected: 0 },
        struct { name: string, input: any, expected: uint64 } { name: "u64_plus4k_plus1_64", input: u64_plus4k_plus1_64, expected: U64 },
        struct { name: string, input: any, expected: uint64 } { name: "u64_plust44_plus1_32", input: u64_plust44_plus1_32, expected: U64 }
    ]
    for test in uint64_tests {
        let mutable converted: uint64 = 0
        when test.input is {
            float32 as v => {
                converted = v as uint64
            }
            float as v => {
                converted = v as uint64
            }
        }
        want(test.name, converted, test.expected)
    }
    fmt::println("Below this are 'golden' results to check for consistency across platforms.  Overflow behavior is not necessarily what we want")
    let u8plus2 = id(257 as float)
    let p8minus1 = id(126 as float32)
    let n8plus2 = id((-126) as float)
    let n8minusone = id((-129) as float32)
    fmt::println("\nuint8 conversions")
    let uint8_tests: [struct { name: string, input: any }] = [
        struct { name: string, input: any } { name: "minus1_32", input: minus1_32 },
        struct { name: string, input: any } { name: "minus1_64", input: minus1_64 },
        struct { name: string, input: any } { name: "p32_plus4k_plus1", input: p32_plus4k_plus1 },
        struct { name: string, input: any } { name: "p64_plus4k_plus1", input: p64_plus4k_plus1 },
        struct { name: string, input: any } { name: "n32_minus4k", input: n32_minus4k },
        struct { name: string, input: any } { name: "n64_minus4k", input: n64_minus4k },
        struct { name: string, input: any } { name: "inf_32", input: inf_32 },
        struct { name: string, input: any } { name: "inf_64", input: inf_64 },
        struct { name: string, input: any } { name: "ninf_32", input: ninf_32 },
        struct { name: string, input: any } { name: "ninf_64", input: ninf_64 },
        struct { name: string, input: any } { name: "u64_plus4k_plus1_64", input: u64_plus4k_plus1_64 },
        struct { name: string, input: any } { name: "u64_plust44_plus1_32", input: u64_plust44_plus1_32 },
        struct { name: string, input: any } { name: "u8plus2", input: u8plus2 },
        struct { name: string, input: any } { name: "p8minus1", input: p8minus1 },
        struct { name: string, input: any } { name: "n8plus2", input: n8plus2 },
        struct { name: string, input: any } { name: "n8minusone", input: n8minusone }
    ]
    for test in uint8_tests {
        let mutable converted: uint8 = 0
        when test.input is {
            float32 as v => {
                converted = v as uint8
            }
            float as v => {
                converted = v as uint8
            }
        }
        log(test.name, converted)
    }
    fmt::println("\nint8 conversions")
    let int8_tests: [struct { name: string, input: any }] = [
        struct { name: string, input: any } { name: "minus1_32", input: minus1_32 },
        struct { name: string, input: any } { name: "minus1_64", input: minus1_64 },
        struct { name: string, input: any } { name: "p32_plus4k_plus1", input: p32_plus4k_plus1 },
        struct { name: string, input: any } { name: "p64_plus4k_plus1", input: p64_plus4k_plus1 },
        struct { name: string, input: any } { name: "n32_minus4k", input: n32_minus4k },
        struct { name: string, input: any } { name: "n64_minus4k", input: n64_minus4k },
        struct { name: string, input: any } { name: "inf_32", input: inf_32 },
        struct { name: string, input: any } { name: "inf_64", input: inf_64 },
        struct { name: string, input: any } { name: "ninf_32", input: ninf_32 },
        struct { name: string, input: any } { name: "ninf_64", input: ninf_64 },
        struct { name: string, input: any } { name: "u64_plus4k_plus1_64", input: u64_plus4k_plus1_64 },
        struct { name: string, input: any } { name: "u64_plust44_plus1_32", input: u64_plust44_plus1_32 },
        struct { name: string, input: any } { name: "u8plus2", input: u8plus2 },
        struct { name: string, input: any } { name: "p8minus1", input: p8minus1 },
        struct { name: string, input: any } { name: "n8plus2", input: n8plus2 },
        struct { name: string, input: any } { name: "n8minusone", input: n8minusone }
    ]
    for test in int8_tests {
        let mutable converted: int8 = 0
        when test.input is {
            float32 as v => {
                converted = v as int8
            }
            float as v => {
                converted = v as int8
            }
        }
        log(test.name, converted)
    }
}
