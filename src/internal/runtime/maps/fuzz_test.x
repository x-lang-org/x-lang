// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/runtime/maps/fuzz_test.go
module maps_test

import bytes
import encoding.binary
import fmt
import internal.runtime.maps
import reflect
import testing
import unsafe

// The input to FuzzTable is a binary-encoded array of fuzzCommand structs.
// Each fuzz call begins with an empty Map[uint16, uint32].
// Each command is then executed on the map in sequence. Operations with
// output (e.g., Get) are verified against a reference map.
struct FuzzCommand {
    export op: FuzzOp,
    export key: uint16,
    export elem: uint32,
}

//go:linkname fuzz_command_size internal/runtime/maps.fuzzCommandSize
// Encoded size of fuzzCommand.
let fuzz_command_size = binary::size(FuzzCommand {})

type FuzzOp = uint8

const FUZZ_OP_GET: FuzzOp = 0

const FUZZ_OP_PUT: FuzzOp = 1

const FUZZ_OP_DELETE: FuzzOp = 2

function encode(fc: [FuzzCommand]) -> [byte] {
    let mutable buf = bytes::Buffer {}
    {
        let err = binary::write(&buf, binary::little_endian, fc)
        if err != nil {
            panic(fmt::sprintf("error writing %v: %v", fc, err))
        }
    }
    return buf.bytes()
}

function decode(mutable b: [byte]) -> [FuzzCommand] {
    let entries = b.length() / fuzz_command_size
    let useful_size = entries * fuzz_command_size
    b = b[..<useful_size]
    let mutable fc = ([FuzzCommand])::with_length(entries)
    let buf = bytes::new_reader(b)
    {
        let err = binary::read(buf, binary::little_endian, &fc)
        if err != nil {
            panic(fmt::sprintf("error reading %v: %v", b, err))
        }
    }
    return fc
}

//go:linkname test_encode_decode internal/runtime/maps.TestEncodeDecode
export function test_encode_decode(mutable t: &testing::T) {
    let fc: [FuzzCommand] = [FuzzCommand { op: FUZZ_OP_PUT, key: 123, elem: 456 }, FuzzCommand { op: FUZZ_OP_GET, key: 123 }]
    let mutable b = encode(fc)
    let mutable got = decode(b)
    if not reflect::deep_equal(fc, got) {
        t.errorf("encode-decode roundtrip got %+v want %+v", got, fc)
    }
    b = b.appending(42)
    got = decode(b)
    if not reflect::deep_equal(fc, got) {
        t.errorf("encode-decode (extra byte) roundtrip got %+v want %+v", got, fc)
    }
}

//go:linkname fuzz_table internal/runtime/maps.FuzzTable
export function fuzz_table(mutable f: &testing::F) {
    f.add(encode([FuzzCommand { op: FUZZ_OP_PUT, key: 123, elem: 456 }, FuzzCommand { op: FUZZ_OP_DELETE, key: 123 }, FuzzCommand { op: FUZZ_OP_GET, key: 123 }]))
    f.add(encode([
        FuzzCommand { op: FUZZ_OP_PUT, key: 1, elem: 101 },
        FuzzCommand { op: FUZZ_OP_PUT, key: 2, elem: 102 },
        FuzzCommand { op: FUZZ_OP_PUT, key: 3, elem: 103 },
        FuzzCommand { op: FUZZ_OP_PUT, key: 4, elem: 104 },
        FuzzCommand { op: FUZZ_OP_PUT, key: 5, elem: 105 },
        FuzzCommand { op: FUZZ_OP_PUT, key: 6, elem: 106 },
        FuzzCommand { op: FUZZ_OP_PUT, key: 7, elem: 107 },
        FuzzCommand { op: FUZZ_OP_PUT, key: 8, elem: 108 },
        FuzzCommand { op: FUZZ_OP_GET, key: 1 }, FuzzCommand { op: FUZZ_OP_DELETE, key: 2 },
        FuzzCommand { op: FUZZ_OP_PUT, key: 2, elem: 42 }, FuzzCommand { op: FUZZ_OP_GET, key: 2 }
    ]))
    f.fuzz(function(mutable t: &testing::T, in: [byte]) {
        let fc = decode(in)
        if fc.length() == 0 {
            return
        }
        let (m, typ) = maps::new_test_map<uint16, uint32>(8)
        let mutable ref = ({uint16: uint32})::new()
        for c in fc {
            when c.op is {
                FUZZ_OP_GET => {
                    let (elem_ptr, ok) = m.get(typ, (&c.key) as unsafe::Pointer)
                    let (ref_elem, ref_ok) = ref[c.key]
                    if ok != ref_ok {
                        t.errorf("Get(%d) got ok %v want ok %v", c.key, ok, ref_ok)
                    }
                    if not ok {
                        continue
                    }
                    let got_elem = *(elem_ptr as &uint32)
                    if got_elem != ref_elem {
                        t.errorf("Get(%d) got %d want %d", c.key, got_elem, ref_elem)
                    }
                }
                FUZZ_OP_PUT => {
                    m.put(typ, (&c.key) as unsafe::Pointer, (&c.elem) as unsafe::Pointer)
                    ref[c.key] = c.elem
                }
                FUZZ_OP_DELETE => {
                    m.delete(typ, (&c.key) as unsafe::Pointer)
                    ref.remove(c.key)
                }
                _ => {
                    continue
                }
            }
        }
    })
}
