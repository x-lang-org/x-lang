// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/internal/fuzz/mutators_byteslice_test.x
module fuzz

import bytes
import fmt
import testing

struct MockRand {
    values: [integer],
    counter: integer,
    b: boolean,
}

function (mutable mr: &MockRand).uint32() -> uint32 {
    let c = mr.values[mr.counter]
    mr.counter += 1
    return c as uint32
}

function (mutable mr: &MockRand).intn(n: integer) -> integer {
    let c = mr.values[mr.counter]
    mr.counter += 1
    return c % n
}

function (mutable mr: &MockRand).uint32n(n: uint32) -> uint32 {
    let c = mr.values[mr.counter]
    mr.counter += 1
    return (c as uint32) % n
}

function (mutable mr: &MockRand).bool() -> boolean {
    let b = mr.b
    mr.b = not mr.b
    return b
}

function (mr: &MockRand).save(_: &uint64, _: &uint64) {
    panic("unimplemented")
}

function (mr: &MockRand).restore(_: uint64, _: uint64) {
    panic("unimplemented")
}

export function test_byte_slice_mutators(mutable t: &testing::T) {
    for tc in (([struct { name: string, mutator: (&Mutator, [byte]) -> [byte], rand_vals: [integer], input: [byte], expected: [byte] }]) { struct { name: string, mutator: (&Mutator, [byte]) -> [byte], rand_vals: [integer], input: [byte], expected: [byte] } {
        name: "byteSliceRemoveBytes",
        mutator: byte_slice_remove_bytes,
        input: [1, 2, 3, 4],
        expected: [4],
    }, struct { name: string, mutator: (&Mutator, [byte]) -> [byte], rand_vals: [integer], input: [byte], expected: [byte] } {
        name: "byteSliceInsertRandomBytes",
        mutator: byte_slice_insert_random_bytes,
        input: ([byte])::with_length_and_capacity(4, 8),
        expected: [3, 4, 5, 0, 0, 0, 0],
    }, struct { name: string, mutator: (&Mutator, [byte]) -> [byte], rand_vals: [integer], input: [byte], expected: [byte] } {
        name: "byteSliceDuplicateBytes",
        mutator: byte_slice_duplicate_bytes,
        input: ([byte])::with_capacity(13).extend(([byte]) { 1, 2, 3, 4 }),
        expected: [1, 1, 2, 3, 4, 2, 3, 4],
    }, struct { name: string, mutator: (&Mutator, [byte]) -> [byte], rand_vals: [integer], input: [byte], expected: [byte] } {
        name: "byteSliceOverwriteBytes",
        mutator: byte_slice_overwrite_bytes,
        input: [1, 2, 3, 4],
        expected: [1, 1, 3, 4],
    }, struct { name: string, mutator: (&Mutator, [byte]) -> [byte], rand_vals: [integer], input: [byte], expected: [byte] } {
        name: "byteSliceBitFlip",
        mutator: byte_slice_bit_flip,
        input: [1, 2, 3, 4],
        expected: [3, 2, 3, 4],
    }, struct { name: string, mutator: (&Mutator, [byte]) -> [byte], rand_vals: [integer], input: [byte], expected: [byte] } {
        name: "byteSliceXORByte",
        mutator: byte_slice_xor_byte,
        input: [1, 2, 3, 4],
        expected: [3, 2, 3, 4],
    }, struct { name: string, mutator: (&Mutator, [byte]) -> [byte], rand_vals: [integer], input: [byte], expected: [byte] } {
        name: "byteSliceSwapByte",
        mutator: byte_slice_swap_byte,
        input: [1, 2, 3, 4],
        expected: [2, 1, 3, 4],
    }, struct { name: string, mutator: (&Mutator, [byte]) -> [byte], rand_vals: [integer], input: [byte], expected: [byte] } {
        name: "byteSliceArithmeticUint8",
        mutator: byte_slice_arithmetic_uint8,
        input: [1, 2, 3, 4],
        expected: [255, 2, 3, 4],
    }, struct { name: string, mutator: (&Mutator, [byte]) -> [byte], rand_vals: [integer], input: [byte], expected: [byte] } {
        name: "byteSliceArithmeticUint16",
        mutator: byte_slice_arithmetic_uint16,
        input: [1, 2, 3, 4],
        expected: [1, 3, 3, 4],
    }, struct { name: string, mutator: (&Mutator, [byte]) -> [byte], rand_vals: [integer], input: [byte], expected: [byte] } {
        name: "byteSliceArithmeticUint32",
        mutator: byte_slice_arithmetic_uint32,
        input: [1, 2, 3, 4],
        expected: [2, 2, 3, 4],
    }, struct { name: string, mutator: (&Mutator, [byte]) -> [byte], rand_vals: [integer], input: [byte], expected: [byte] } {
        name: "byteSliceArithmeticUint64",
        mutator: byte_slice_arithmetic_uint64,
        input: [1, 2, 3, 4, 5, 6, 7, 8],
        expected: [2, 2, 3, 4, 5, 6, 7, 8],
    }, struct { name: string, mutator: (&Mutator, [byte]) -> [byte], rand_vals: [integer], input: [byte], expected: [byte] } {
        name: "byteSliceOverwriteInterestingUint8",
        mutator: byte_slice_overwrite_interesting_uint8,
        input: [1, 2, 3, 4],
        expected: [255, 2, 3, 4],
    }, struct { name: string, mutator: (&Mutator, [byte]) -> [byte], rand_vals: [integer], input: [byte], expected: [byte] } {
        name: "byteSliceOverwriteInterestingUint16",
        mutator: byte_slice_overwrite_interesting_uint16,
        input: [1, 2, 3, 4],
        expected: [255, 127, 3, 4],
    }, struct { name: string, mutator: (&Mutator, [byte]) -> [byte], rand_vals: [integer], input: [byte], expected: [byte] } {
        name: "byteSliceOverwriteInterestingUint32",
        mutator: byte_slice_overwrite_interesting_uint32,
        input: [1, 2, 3, 4],
        expected: [250, 0, 0, 250],
    }, struct { name: string, mutator: (&Mutator, [byte]) -> [byte], rand_vals: [integer], input: [byte], expected: [byte] } {
        name: "byteSliceInsertConstantBytes",
        mutator: byte_slice_insert_constant_bytes,
        input: ([byte])::with_capacity(8).extend(([byte]) { 1, 2, 3, 4 }),
        expected: [3, 3, 3, 1, 2, 3, 4],
    }, struct { name: string, mutator: (&Mutator, [byte]) -> [byte], rand_vals: [integer], input: [byte], expected: [byte] } {
        name: "byteSliceOverwriteConstantBytes",
        mutator: byte_slice_overwrite_constant_bytes,
        input: [1, 2, 3, 4],
        expected: [3, 3, 3, 4],
    }, struct { name: string, mutator: (&Mutator, [byte]) -> [byte], rand_vals: [integer], input: [byte], expected: [byte] } {
        name: "byteSliceShuffleBytes",
        mutator: byte_slice_shuffle_bytes,
        input: [1, 2, 3, 4],
        expected: [2, 3, 1, 4],
    }, struct { name: string, mutator: (&Mutator, [byte]) -> [byte], rand_vals: [integer], input: [byte], expected: [byte] } {
        name: "byteSliceSwapBytes",
        mutator: byte_slice_swap_bytes,
        rand_vals: [0, 2, 0, 2],
        input: ([byte])::with_capacity(9).extend(([byte]) { 1, 2, 3, 4 }),
        expected: [3, 2, 1, 4],
    } }) {
        t.run(tc.name, function(mutable t: &testing::T) {
            let mutable r = &MockRand { values: [0, 1, 2, 3, 4, 5] }
            if tc.rand_vals != nil {
                r.values = tc.rand_vals
            }
            let m = &Mutator { r: r }
            let b = tc.mutator(m, tc.input)
            if not bytes::equal(b, tc.expected) {
                t.errorf("got %x, want %x", b, tc.expected)
            }
        })
    }
}

export function benchmark_byte_slice_mutators(mutable b: &testing::B) {
    let tests = ([struct { name: string, mutator: (&Mutator, [byte]) -> [byte] }; 18]) { struct { name: string, mutator: (&Mutator, [byte]) -> [byte] } { name: "RemoveBytes", mutator: byte_slice_remove_bytes }, struct { name: string, mutator: (&Mutator, [byte]) -> [byte] } { name: "InsertRandomBytes", mutator: byte_slice_insert_random_bytes }, struct { name: string, mutator: (&Mutator, [byte]) -> [byte] } { name: "DuplicateBytes", mutator: byte_slice_duplicate_bytes }, struct { name: string, mutator: (&Mutator, [byte]) -> [byte] } { name: "OverwriteBytes", mutator: byte_slice_overwrite_bytes }, struct { name: string, mutator: (&Mutator, [byte]) -> [byte] } { name: "BitFlip", mutator: byte_slice_bit_flip }, struct { name: string, mutator: (&Mutator, [byte]) -> [byte] } { name: "XORByte", mutator: byte_slice_xor_byte }, struct { name: string, mutator: (&Mutator, [byte]) -> [byte] } { name: "SwapByte", mutator: byte_slice_swap_byte }, struct { name: string, mutator: (&Mutator, [byte]) -> [byte] } { name: "ArithmeticUint8", mutator: byte_slice_arithmetic_uint8 }, struct { name: string, mutator: (&Mutator, [byte]) -> [byte] } { name: "ArithmeticUint16", mutator: byte_slice_arithmetic_uint16 }, struct { name: string, mutator: (&Mutator, [byte]) -> [byte] } { name: "ArithmeticUint32", mutator: byte_slice_arithmetic_uint32 }, struct { name: string, mutator: (&Mutator, [byte]) -> [byte] } { name: "ArithmeticUint64", mutator: byte_slice_arithmetic_uint64 }, struct { name: string, mutator: (&Mutator, [byte]) -> [byte] } { name: "OverwriteInterestingUint8", mutator: byte_slice_overwrite_interesting_uint8 }, struct { name: string, mutator: (&Mutator, [byte]) -> [byte] } { name: "OverwriteInterestingUint16", mutator: byte_slice_overwrite_interesting_uint16 }, struct { name: string, mutator: (&Mutator, [byte]) -> [byte] } { name: "OverwriteInterestingUint32", mutator: byte_slice_overwrite_interesting_uint32 }, struct { name: string, mutator: (&Mutator, [byte]) -> [byte] } { name: "InsertConstantBytes", mutator: byte_slice_insert_constant_bytes }, struct { name: string, mutator: (&Mutator, [byte]) -> [byte] } { name: "OverwriteConstantBytes", mutator: byte_slice_overwrite_constant_bytes }, struct { name: string, mutator: (&Mutator, [byte]) -> [byte] } { name: "ShuffleBytes", mutator: byte_slice_shuffle_bytes }, struct { name: string, mutator: (&Mutator, [byte]) -> [byte] } { name: "SwapBytes", mutator: byte_slice_swap_bytes } }
    for tc in tests {
        b.run(tc.name, function(mutable b: &testing::B) {
            {
                let mutable size_iter_0 = 64
                while size_iter_0 <= 1024 {
                    let mutable size = size_iter_0
                    b.run(fmt::sprintf("%d", size), function(b: &testing::B) {
                        let m = &Mutator { r: new_pcg_rand() }
                        let input = ([byte])::with_length(size)
                        {
                            let mutable i = 0
                            while i < b.n {
                                tc.mutator(m, input)
                                i += 1
                            }
                        }
                    })
                    size_iter_0 *= 2
                }
            }
        })
    }
}
