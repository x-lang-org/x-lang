// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/fuzz/mutator.go
module fuzz

import encoding.binary
import fmt
import math
import unsafe

struct Mutator {
    r: MutatorRand,
    scratch: [byte],
}

function new_mutator() -> &Mutator {
    return &Mutator { r: new_pcg_rand() }
}

function (m: &Mutator).rand(n: integer) -> integer {
    return m.r.intn(n)
}

function (m: &Mutator).rand_byte_order() -> binary::ByteOrder {
    if m.r.bool() {
        return binary::little_endian
    }
    return binary::big_endian
}

// Mutator.choose_len chooses length of range mutation in range [1,n]. It gives
// preference to shorter ranges.
function (mutable m: &Mutator).choose_len(n: integer) -> integer {
    {
        let x = m.rand(100)
        when {
            x < 90 => {
                return m.rand(min(8, n)) + 1
            }
            x < 99 => {
                return m.rand(min(32, n)) + 1
            }
            _ => {
                return m.rand(n) + 1
            }
        }
    }
}

// Mutator.mutate performs several mutations on the provided values.
function (mutable m: &Mutator).mutate(mutable vals: [any], max_bytes: integer) {
    let max_per_val = max_bytes / vals.length() - 100
    let i = m.rand(vals.length())
    when vals[i] is {
        integer as v => {
            vals[i] = m.mutate_int(v as int64, MAX_INT) as integer
        }
        int8 as v => {
            vals[i] = m.mutate_int(v as int64, math::MAX_INT8) as int8
        }
        int16 as v => {
            vals[i] = m.mutate_int(v as int64, math::MAX_INT16) as int16
        }
        int64 as v => {
            vals[i] = m.mutate_int(v, math::MAX_INT64)
        }
        uint as v => {
            vals[i] = m.mutate_u_int(v as uint64, MAX_UINT) as uint
        }
        uint16 as v => {
            vals[i] = m.mutate_u_int(v as uint64, math::MAX_UINT16) as uint16
        }
        uint32 as v => {
            vals[i] = m.mutate_u_int(v as uint64, math::MAX_UINT32) as uint32
        }
        uint64 as v => {
            vals[i] = m.mutate_u_int(v, math::MAX_UINT64)
        }
        float32 as v => {
            vals[i] = m.mutate_float(v as float, math::MAX_FLOAT32) as float32
        }
        float as v => {
            vals[i] = m.mutate_float(v, math::MAX_FLOAT64)
        }
        boolean as v => {
            if m.rand(2) == 1 {
                vals[i] = not v
            }
        }
        character as v => {
            vals[i] = m.mutate_int(v as int64, math::MAX_INT32) as character
        }
        byte as v => {
            vals[i] = m.mutate_u_int(v as uint64, math::MAX_UINT8) as byte
        }
        string as v => {
            if v.length() > max_per_val {
                panic(fmt::sprintf("cannot mutate bytes of length %d", v.length()))
            }
            if m.scratch.capacity() < max_per_val {
                m.scratch = ([byte])::with_capacity(max_per_val).extend(v)
            } else {
                m.scratch = m.scratch[..<v.length()]
                m.scratch.copy_from(v)
            }
            m.mutate_bytes(&m.scratch)
            vals[i] = m.scratch as string
        }
        [byte] as v => {
            if v.length() > max_per_val {
                panic(fmt::sprintf("cannot mutate bytes of length %d", v.length()))
            }
            if m.scratch.capacity() < max_per_val {
                m.scratch = ([byte])::with_capacity(max_per_val).extend(v)
            } else {
                m.scratch = m.scratch[..<v.length()]
                m.scratch.copy_from(v)
            }
            m.mutate_bytes(&m.scratch)
            vals[i] = m.scratch
        }
        _ => {
            panic(fmt::sprintf("type not supported for mutating: %T", vals[i]))
        }
    }
}

function (mutable m: &Mutator).mutate_int(mutable v: int64, max_value: int64) -> int64 {
    let mutable max: int64 = 0
    loop {
        max = 100
        when m.rand(2) is {
            0 => {
                if v >= max_value {
                    continue
                }
                if v > 0 and max_value - v < max {
                    max = max_value - v
                }
                v += (1 + m.rand(max as integer)) as int64
                return v
            }
            1 => {
                if v <= -max_value {
                    continue
                }
                if v < 0 and max_value + v < max {
                    max = max_value + v
                }
                v -= (1 + m.rand(max as integer)) as int64
                return v
            }
        }
    }
}

function (mutable m: &Mutator).mutate_u_int(mutable v: uint64, max_value: uint64) -> uint64 {
    let mutable max: uint64 = 0
    loop {
        max = 100
        when m.rand(2) is {
            0 => {
                if v >= max_value {
                    continue
                }
                if v > 0 and max_value - v < max {
                    max = max_value - v
                }
                v += (1 + m.rand(max as integer)) as uint64
                return v
            }
            1 => {
                if v <= 0 {
                    continue
                }
                if v < max {
                    max = v
                }
                v -= (1 + m.rand(max as integer)) as uint64
                return v
            }
        }
    }
}

function (mutable m: &Mutator).mutate_float(mutable v: float, max_value: float) -> float {
    let mutable max: float = 0.0
    loop {
        when m.rand(4) is {
            0 => {
                if v >= max_value {
                    continue
                }
                max = 100
                if v > 0 and max_value - v < max {
                    max = max_value - v
                }
                v += (1 + m.rand(max as integer)) as float
                return v
            }
            1 => {
                if v <= -max_value {
                    continue
                }
                max = 100
                if v < 0 and max_value + v < max {
                    max = max_value + v
                }
                v -= (1 + m.rand(max as integer)) as float
                return v
            }
            2 => {
                let abs_v = math::abs(v)
                if v == 0 or abs_v >= max_value {
                    continue
                }
                max = 10
                if max_value / abs_v < max {
                    max = max_value / abs_v
                }
                v *= (1 + m.rand(max as integer)) as float
                return v
            }
            3 => {
                if v == 0 {
                    continue
                }
                v /= (1 + m.rand(10)) as float
                return v
            }
        }
    }
}

type ByteSliceMutator = (&Mutator, [byte]) -> [byte]

let byte_slice_mutators: [ByteSliceMutator] = [
    byte_slice_remove_bytes, byte_slice_insert_random_bytes, byte_slice_duplicate_bytes,
    byte_slice_overwrite_bytes, byte_slice_bit_flip, byte_slice_xor_byte, byte_slice_swap_byte,
    byte_slice_arithmetic_uint8, byte_slice_arithmetic_uint16, byte_slice_arithmetic_uint32,
    byte_slice_arithmetic_uint64, byte_slice_overwrite_interesting_uint8,
    byte_slice_overwrite_interesting_uint16, byte_slice_overwrite_interesting_uint32,
    byte_slice_insert_constant_bytes, byte_slice_overwrite_constant_bytes,
    byte_slice_shuffle_bytes, byte_slice_swap_bytes
]

function (mutable m: &Mutator).mutate_bytes(mutable ptr_b: &[byte]) {
    let mutable b = *ptr_b
    defer function() {
        if unsafe::slice_data(*ptr_b) != unsafe::slice_data(b) {
            panic("data moved to new address")
        }
        *ptr_b = b
    }()
    loop {
        let mut = byte_slice_mutators[m.rand(byte_slice_mutators.length())]
        {
            let mutated = mut(m, b)
            if mutated != nil {
                b = mutated
                return
            }
        }
    }
}

let interesting8: [int8] = [-128, -1, 0, 1, 16, 32, 64, 100, 127]

let mutable interesting16: [int16] = [-32768, -129, 128, 255, 256, 512, 1000, 1024, 4096, 32767]

let mutable interesting32: [int32] = [-2147483648, -100663046, -32769, 32768, 65535, 65536, 100663045, 2147483647]

const MAX_UINT = (~(0 as uint)) as uint64

const MAX_INT = (MAX_UINT >> 1) as int64

function init() {
    for v in interesting8 {
        interesting16 = interesting16.appending(v as int16)
    }
    for v in interesting16 {
        interesting32 = interesting32.appending(v as int32)
    }
}
