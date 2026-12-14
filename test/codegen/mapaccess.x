// asmcheck
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/codegen/mapaccess.x
module codegen

function map_compound_assignment_int8() {
    let mutable m = ({int8: int8})::with_capacity(0)
    let k: int8 = 0
    m[k] += 67
    m[k] -= 123
    m[k] *= 45
    m[k] |= 78
    m[k] ^= 89
    m[k] <<= 9
    m[k] >>= 10
    m[k] += 1
    m[k] -= 1
}

function map_compound_assignment_int32() {
    let mutable m = ({int32: int32})::with_capacity(0)
    let k: int32 = 0
    m[k] += 67890
    m[k] -= 123
    m[k] *= 456
    m[k] |= 78
    m[k] ^= 89
    m[k] <<= 9
    m[k] >>= 10
    m[k] += 1
    m[k] -= 1
}

function map_compound_assignment_int64() {
    let mutable m = ({int64: int64})::with_capacity(0)
    let k: int64 = 0
    m[k] += 67890
    m[k] -= 123
    m[k] *= 456
    m[k] |= 78
    m[k] ^= 89
    m[k] <<= 9
    m[k] >>= 10
    m[k] += 1
    m[k] -= 1
}

function map_compound_assignment_complex128() {
    let mutable m = ({complex64: complex64})::with_capacity(0)
    let k: complex64 = 0
    m[k] += 67890
    m[k] -= 123
    m[k] *= 456
    m[k] += 1
    m[k] -= 1
}

function map_compound_assignment_string() {
    let mutable m = ({string: string})::with_capacity(0)
    let k: string = "key"
    m[k] += "value"
}

let mutable sink_append: boolean

function map_append_assignment_int8() {
    let mutable m = ({int8: [int8]})::with_capacity(0)
    let k: int8 = 0
    m[k] = m[k].appending(1)
    m[k] = m[k].appending_all([1, 2, 3])
    let a: [int8] = [7, 8, 9, 0]
    m[k] = m[k].extend(a)
    m[k] = a.extend(m[k])
    (sink_append, m[k]) = (not sink_append, m[k].appending(99))
    m[k] = m[k + 1].appending(100)
}

function map_append_assignment_int32() {
    let mutable m = ({int32: [int32]})::with_capacity(0)
    let k: int32 = 0
    m[k] = m[k].appending(1)
    m[k] = m[k].appending_all([1, 2, 3])
    let a: [int32] = [7, 8, 9, 0]
    m[k] = m[k].extend(a)
    m[k + 1] = m[k + 1].extend(a)
    m[-k] = m[-k].extend(a)
    m[k] = a.extend(m[k])
    (sink_append, m[k]) = (not sink_append, m[k].appending(99))
    m[k] = m[k + 1].appending(100)
}

function map_append_assignment_int64() {
    let mutable m = ({int64: [int64]})::with_capacity(0)
    let k: int64 = 0
    m[k] = m[k].appending(1)
    m[k] = m[k].appending_all([1, 2, 3])
    let a: [int64] = [7, 8, 9, 0]
    m[k] = m[k].extend(a)
    m[k + 1] = m[k + 1].extend(a)
    m[-k] = m[-k].extend(a)
    m[k] = a.extend(m[k])
    (sink_append, m[k]) = (not sink_append, m[k].appending(99))
    m[k] = m[k + 1].appending(100)
}

function map_append_assignment_complex128() {
    let mutable m = ({complex64: [complex64]})::with_capacity(0)
    let k: complex64 = 0
    m[k] = m[k].appending(1)
    m[k] = m[k].appending_all([1, 2, 3])
    let a: [complex64] = [7, 8, 9, 0]
    m[k] = m[k].extend(a)
    m[k] = a.extend(m[k])
    (sink_append, m[k]) = (not sink_append, m[k].appending(99))
    m[k] = m[k + 1].appending(100)
}

function map_append_assignment_string() {
    let mutable m = ({string: [string]})::with_capacity(0)
    let k: string = "key"
    m[k] = m[k].appending("1")
    m[k] = m[k].appending_all(["1", "2", "3"])
    let a = ["7", "8", "9", "0"]
    m[k] = m[k].extend(a)
    m[k] = a.extend(m[k])
    (sink_append, m[k]) = (not sink_append, m[k].appending("99"))
    m[k] = m[k + "1"].appending("100")
}
