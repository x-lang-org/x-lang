// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import "C" as c

//export ReturnEmpty
export function return_empty() {
    return
}

//export ReturnOnlyUint8
export function return_only_uint8() -> (uint8, uint8, uint8) {
    return (1, 2, 3)
}

//export ReturnOnlyUint16
export function return_only_uint16() -> (uint16, uint16, uint16) {
    return (1, 2, 3)
}

//export ReturnOnlyUint32
export function return_only_uint32() -> (uint32, uint32, uint32) {
    return (1, 2, 3)
}

//export ReturnOnlyUint64
export function return_only_uint64() -> (uint64, uint64, uint64) {
    return (1, 2, 3)
}

//export ReturnOnlyInt
export function return_only_int() -> (integer, integer, integer) {
    return (1, 2, 3)
}

//export ReturnOnlyPtr
export function return_only_ptr() -> (&integer, &integer, &integer) {
    let (mutable a, mutable b, mutable c) = (1, 2, 3)
    return (&a, &b, &c)
}

//export ReturnString
export function return_string() -> string {
    return "hello"
}

//export ReturnByteSlice
export function return_byte_slice() -> [byte] {
    return ([byte]) { 1, 2, 3 }
}

//export InputAndReturnUint8
export function input_and_return_uint8(mutable a: uint8, mutable b: uint8, mutable c: uint8) -> (uint8, uint8, uint8) {
    return (a, b, c)
}

//export MixedTypes
export function mixed_types(mutable a: uint8, mutable b: uint16, mutable c: uint32, mutable d: uint64, mutable e: integer, mutable f: &integer) -> (uint8, uint16, uint32, uint64, integer, &integer) {
    return (a, b, c, d, e, f)
}
