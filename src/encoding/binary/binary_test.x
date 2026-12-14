// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/encoding/binary/binary_test.go
module binary

import bytes
import fmt
import internal.asan
import io
import math
import reflect
import strings
import sync
import testing
import unsafe

export struct Struct {
    export int8: int8,
    export int16: int16,
    export int32: int32,
    export int64: int64,
    export uint8: uint8,
    export uint16: uint16,
    export uint32: uint32,
    export uint64: uint64,
    export float32: float32,
    export float64: float,
    export complex64: complex32,
    export complex128: complex64,
    export array: [uint8; 4],
    export bool: boolean,
    export bool_array: [boolean; 4],
}

export struct T {
    export int: integer,
    export uint: uint,
    export uintptr: uintptr,
    export array: [integer; 4],
}

let mutable s = Struct {
    int8: 0x01,
    int16: 0x0203,
    int32: 0x04050607,
    int64: 0x08090a0b0c0d0e0f,
    uint8: 0x10,
    uint16: 0x1112,
    uint32: 0x13141516,
    uint64: 0x1718191a1b1c1d1e,
    float32: math::float32frombits(0x1f202122),
    float64: math::float64frombits(0x232425262728292a),
    complex64: complex(math::float32frombits(0x2b2c2d2e), math::float32frombits(0x2f303132)),
    complex128: complex(math::float64frombits(0x333435363738393a), math::float64frombits(0x3b3c3d3e3f404142)),
    array: [0x43, 0x44, 0x45, 0x46],
    bool: true,
    bool_array: [true, false, true, false],
}

let big: [byte] = [
    1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25,
    26, 27, 28, 29, 30, 31, 32, 33, 34, 35, 36, 37, 38, 39, 40, 41, 42, 43, 44, 45, 46, 47, 48,
    49, 50, 51, 52, 53, 54, 55, 56, 57, 58, 59, 60, 61, 62, 63, 64, 65, 66, 67, 68, 69, 70, 1,
    1, 0, 1, 0
]

let little: [byte] = [
    1, 3, 2, 7, 6, 5, 4, 15, 14, 13, 12, 11, 10, 9, 8, 16, 18, 17, 22, 21, 20, 19, 30, 29, 28,
    27, 26, 25, 24, 23, 34, 33, 32, 31, 42, 41, 40, 39, 38, 37, 36, 35, 46, 45, 44, 43, 50, 49,
    48, 47, 58, 57, 56, 55, 54, 53, 52, 51, 66, 65, 64, 63, 62, 61, 60, 59, 67, 68, 69, 70, 1,
    1, 0, 1, 0
]

let src: [byte] = [1, 2, 3, 4, 5, 6, 7, 8]

let res: [int32] = [0x01020304, 0x05060708]

let mutable putbuf: [byte] = [0, 0, 0, 0, 0, 0, 0, 0]

function check_result(mutable t: &testing::T, dir: string, order: ByteOrder, err: Error, have: any, want: any) {
    t.common.helper()
    if err != nil {
        t.common.errorf("%v %v: %v", dir, order, err)
        return
    }
    if not reflect::deep_equal(have, want) {
        t.common.errorf("%v %v:\n\thave %+v\n\twant %+v", dir, order, have, want)
    }
}

let encoders: [struct { name: string, fn: (ByteOrder, any) -> ([byte], Error) }] = [struct { name: string, fn: (ByteOrder, any) -> ([byte], Error) } { name: "Write", fn: function(order: ByteOrder, data: any) -> ([byte], Error) {
    let mutable buf = &bytes::Buffer {}
    let err = write(buf, order, data)
    return (buf.bytes(), err)
} }, struct { name: string, fn: (ByteOrder, any) -> ([byte], Error) } { name: "Encode", fn: function(order: ByteOrder, data: any) -> ([byte], Error) {
    let size = size(data)
    let mutable buf: [byte] = nil
    if size > 0 {
        buf = ([byte])::with_length(size(data))
    }
    let (n, err) = encode(buf, order, data)
    if err == nil and n != size {
        return (nil, fmt::errorf("returned size %d instead of %d", n, size))
    }
    return (buf, err)
} }, struct { name: string, fn: (ByteOrder, any) -> ([byte], Error) } { name: "Append", fn: function(order: ByteOrder, data: any) -> ([byte], Error) {
    return append(nil, order, data)
} }]

let decoders: [struct { name: string, fn: (ByteOrder, any, [byte]) -> Error }] = [struct { name: string, fn: (ByteOrder, any, [byte]) -> Error } { name: "Read", fn: function(order: ByteOrder, data: any, buf: [byte]) -> Error {
    return read(bytes::new_reader(buf), order, data)
} }, struct { name: string, fn: (ByteOrder, any, [byte]) -> Error } { name: "Decode", fn: function(order: ByteOrder, data: any, buf: [byte]) -> Error {
    let (n, err) = decode(buf, order, data)
    if err == nil and n != size(data) {
        return fmt::errorf("returned size %d instead of %d", n, size(data))
    }
    return err
} }]

function test_read(mutable t: &testing::T, order: ByteOrder, b: [byte], s1: any) {
    t.common.helper()
    for dec in decoders {
        t.run(dec.name, function(t: &testing::T) {
            let mutable s2 = Struct {}
            let err = dec.fn(order, &s2, b)
            check_result(t, dec.name, order, err, s2, s1)
        })
    }
}

function test_write(mutable t: &testing::T, order: ByteOrder, b: [byte], s1: any) {
    t.common.helper()
    for enc in encoders {
        t.run(enc.name, function(t: &testing::T) {
            let (buf, err) = enc.fn(order, s1)
            check_result(t, enc.name, order, err, buf, b)
        })
    }
}

export function test_little_endian_read(t: &testing::T) {
    test_read(t, little_endian, little, s)
}

export function test_little_endian_write(t: &testing::T) {
    test_write(t, little_endian, little, s)
}

export function test_little_endian_ptr_write(t: &testing::T) {
    test_write(t, little_endian, little, &s)
}

export function test_big_endian_read(t: &testing::T) {
    test_read(t, big_endian, big, s)
}

export function test_big_endian_write(t: &testing::T) {
    test_write(t, big_endian, big, s)
}

export function test_big_endian_ptr_write(t: &testing::T) {
    test_write(t, big_endian, big, &s)
}

export function test_read_slice(mutable t: &testing::T) {
    t.run("Read", function(t: &testing::T) {
        let slice = ([int32])::with_length(2)
        let err = read(bytes::new_reader(src), big_endian, slice)
        check_result(t, "ReadSlice", big_endian, err, slice, res)
    })
    t.run("Decode", function(t: &testing::T) {
        let slice = ([int32])::with_length(2)
        let (_, err) = decode(src, big_endian, slice)
        check_result(t, "ReadSlice", big_endian, err, slice, res)
    })
}

export function test_write_slice(t: &testing::T) {
    test_write(t, big_endian, src, res)
}

export function test_read_bool(mutable t: &testing::T) {
    for dec in decoders {
        t.run(dec.name, function(t: &testing::T) {
            let mutable res: boolean = false
            let mutable err: Error = nil
            err = dec.fn(big_endian, &res, [0])
            check_result(t, dec.name, big_endian, err, res, false)
            res = false
            err = dec.fn(big_endian, &res, [1])
            check_result(t, dec.name, big_endian, err, res, true)
            res = false
            err = dec.fn(big_endian, &res, [2])
            check_result(t, dec.name, big_endian, err, res, true)
        })
    }
}

export function test_read_bool_slice(mutable t: &testing::T) {
    for dec in decoders {
        t.run(dec.name, function(t: &testing::T) {
            let slice = ([boolean])::with_length(4)
            let err = dec.fn(big_endian, slice, [0, 1, 2, 255])
            check_result(t, dec.name, big_endian, err, slice, [false, true, true, true])
        })
    }
}

// Addresses of arrays are easier to manipulate with reflection than are slices.
let int_arrays: [any] = [
    &([int8; 100])::zero(), &([int16; 100])::zero(), &([int32; 100])::zero(),
    &([int64; 100])::zero(), &([uint8; 100])::zero(), &([uint16; 100])::zero(),
    &([uint32; 100])::zero(), &([uint64; 100])::zero()
]

export function test_slice_round_trip(mutable t: &testing::T) {
    for enc in encoders {
        for dec in decoders {
            t.run(fmt::sprintf("%s,%s", enc.name, dec.name), function(mutable t: &testing::T) {
                for array in int_arrays {
                    let src = reflect::value_of(array).elem()
                    t.run(src.index(0).type().name(), function(mutable t: &testing::T) {
                        let mutable unsigned = false
                        when src.index(0).kind() is {
                            reflect::UINT8 | reflect::UINT16 | reflect::UINT32 | reflect::UINT64 => {
                                unsigned = true
                            }
                        }
                        {
                            let mutable i = 0
                            while i < src.len() {
                                if unsigned {
                                    src.index(i).set_uint((i * 0x07654321) as uint64)
                                } else {
                                    src.index(i).set_int((i * 0x07654321) as int64)
                                }
                                i += 1
                            }
                        }
                        let src_slice = src.slice(0, src.len())
                        let (buf, mutable err) = enc.fn(big_endian, src_slice.interface())
                        if err != nil {
                            t.common.fatal(err)
                        }
                        let dst = reflect::new(src.type()).elem()
                        let dst_slice = dst.slice(0, dst.len())
                        err = dec.fn(big_endian, dst_slice.interface(), buf)
                        if err != nil {
                            t.common.fatal(err)
                        }
                        if not reflect::deep_equal(src.interface(), dst.interface()) {
                            t.common.log(dst)
                            t.common.fatal(src)
                        }
                    })
                }
            })
        }
    }
}

export function test_write_t(mutable t: &testing::T) {
    for enc in encoders {
        t.run(enc.name, function(mutable t: &testing::T) {
            let ts = T {}
            {
                let (_, err) = enc.fn(big_endian, ts)
                if err == nil {
                    t.common.errorf("WriteT: have err == nil, want non-nil")
                }
            }
            let tv = reflect::indirect(reflect::value_of(ts))
            {
                let mutable i = 0
                let n = tv.num_field()
                while i < n {
                    let mutable typ = tv.field(i).type().string()
                    if typ == "[4]int" {
                        typ = "int"
                    }
                    {
                        let (_, err) = enc.fn(big_endian, tv.field(i).interface())
                        if err == nil {
                            t.common.errorf("WriteT.%v: have err == nil, want non-nil", tv.field(i).type())
                        } else if not strings::contains(err.error(), typ) {
                            t.common.errorf("WriteT: have err == %q, want it to mention %s", err, typ)
                        }
                    }
                    i += 1
                }
            }
        })
    }
}

export struct BlankFields {
    export a: uint32,
    _int32: int32,
    export b: float,
    _pad1: [int16; 4],
    export c: byte,
    _pad2: [byte; 7],
    _pad3: struct { f: [float32; 8] },
}

export struct BlankFieldsProbe {
    export a: uint32,
    export p0: int32,
    export b: float,
    export p1: [int16; 4],
    export c: byte,
    export p2: [byte; 7],
    export p3: struct { export f: [float32; 8] },
}

export function test_blank_fields(mutable t: &testing::T) {
    for enc in encoders {
        t.run(enc.name, function(mutable t: &testing::T) {
            let mutable b1 = BlankFields { a: 1234567890, b: 2.718281828, c: 42 }
            let (mutable buf, mutable err) = enc.fn(little_endian, &b1)
            if err != nil {
                t.common.error(err)
            }
            let mutable p = BlankFieldsProbe {}
            {
                let err = read(bytes::new_reader(buf), little_endian, &p)
                if err != nil {
                    t.common.error(err)
                }
            }
            if p.p0 != 0 or p.p1[0] != 0 or p.p2[0] != 0 or p.p3.f[0] != 0 {
                t.common.errorf("non-zero values for originally blank fields: %#v", p)
            }
            (buf, err) = enc.fn(little_endian, &p)
            if err != nil {
                t.common.error(err)
            }
            let mutable b2 = BlankFields {}
            {
                let err = read(bytes::new_reader(buf), little_endian, &b2)
                if err != nil {
                    t.common.error(err)
                }
            }
            if b1.a != b2.a or b1.b != b2.b or b1.c != b2.c {
                t.common.errorf("%#v != %#v", b1, b2)
            }
        })
    }
}

export function test_size_struct_cache(mutable t: &testing::T) {
    struct_size = sync::Map {}
    let count = function() -> integer {
        let mutable i: integer = 0
        struct_size.range(function(_: any, _: any) -> boolean {
            i += 1
            return true
        })
        return i
    }
    let mutable total: integer = 0
    let added = function() -> integer {
        let delta = count() - total
        total += delta
        return delta
    }
    struct Foo {
        export a: uint32,
    }
    struct Bar {
        export a: Struct,
        export b: Foo,
        export c: Struct,
    }
    let testcases: [struct { val: any, want: integer }] = [
        struct { val: any, want: integer } { val: &Foo {}, want: 1 },
        struct { val: any, want: integer } { val: &([Foo; 1])::zero(), want: 0 },
        struct { val: any, want: integer } { val: ([Foo])::with_length(1), want: 0 },
        struct { val: any, want: integer } { val: &Bar {}, want: 1 },
        struct { val: any, want: integer } { val: &Bar {}, want: 0 },
        struct { val: any, want: integer } { val: &struct { export a: Struct } {}, want: 1 },
        struct { val: any, want: integer } { val: &struct { export a: Struct } {}, want: 0 },
        struct { val: any, want: integer } { val: &([struct { export a: Struct }; 1])::zero(), want: 0 },
        struct { val: any, want: integer } { val: ([struct { export a: Struct }])::with_length(1), want: 0 }
    ]
    for tc in testcases {
        if size(tc.val) == -1 {
            t.common.fatalf("Can't get the size of %T", tc.val)
        }
        {
            let n = added()
            if n != tc.want {
                t.common.errorf("Sizing %T added %d entries to the cache, want %d", tc.val, n, tc.want)
            }
        }
    }
}

export function test_size_invalid(mutable t: &testing::T) {
    let testcases: [any] = [
        0 as integer, &integer::zero(), nil as &integer, ([uint; 1])::zero(), &([uint; 1])::zero(),
        nil as &[uint; 1], [], nil as [integer], &([integer])::zero(), nil as &[integer],
        nil as &int8, nil as &uint8, nil as &int16, nil as &uint16, nil as &int32, nil as &uint32,
        nil as &int64, nil as &uint64, nil as &float32, nil as &float, nil as &complex32,
        nil as &complex64
    ]
    for tc in testcases {
        {
            let got = size(tc)
            if got != -1 {
                t.common.errorf("Size(%T) = %d, want -1", tc, got)
            }
        }
    }
}

export struct Unexported {
    a: int32,
}

export function test_unexported_read(mutable t: &testing::T) {
    let mutable buf = bytes::Buffer {}
    let mutable u1 = Unexported { a: 1 }
    {
        let err = write(&buf, little_endian, &u1)
        if err != nil {
            t.common.fatal(err)
        }
    }
    for dec in decoders {
        t.run(dec.name, function(mutable t: &testing::T) {
            defer function() {
                if recover() == nil {
                    t.common.fatal("did not panic")
                }
            }()
            let mutable u2 = Unexported {}
            dec.fn(little_endian, &u2, buf.bytes())
        })
    }
}

export function test_read_error_msg(mutable t: &testing::T) {
    for dec in decoders {
        t.run(dec.name, function(mutable t: &testing::T) {
            let read = function(data: any) {
                let err = dec.fn(little_endian, data, nil)
                let want = fmt::sprintf("binary.%s: invalid type %s", dec.name, reflect::type_of(data).string())
                if err == nil {
                    t.common.errorf("%T: got no error; want %q", data, want)
                    return
                }
                {
                    let got = err.error()
                    if got != want {
                        t.common.errorf("%T: got %q; want %q", data, got, want)
                    }
                }
            }
            read(0)
            let mutable s = &struct {}
            read(&s)
            let mutable p = &s
            read(&p)
        })
    }
}

export function test_read_truncated(mutable t: &testing::T) {
    const DATA = "0123456789abcdef"
    let mutable b1 = ([int32])::with_length(4)
    let mutable b2 = struct { export a: byte, export b: byte, export c: byte, export d: byte, export e: int32, export f: float } {}
    {
        let mutable i = 0
        while i <= DATA.length() {
            let mutable err_want: Error = nil
            when i is {
                0 => {
                    err_want = io::eof
                }
                DATA.length() => {
                    err_want = nil
                }
                _ => {
                    err_want = io::err_unexpected_eof
                }
            }
            {
                let err = read(strings::new_reader(DATA[..<i]), little_endian, &b1)
                if err != err_want {
                    t.common.errorf("Read(%d) with slice: got %v, want %v", i, err, err_want)
                }
            }
            {
                let err = read(strings::new_reader(DATA[..<i]), little_endian, &b2)
                if err != err_want {
                    t.common.errorf("Read(%d) with struct: got %v, want %v", i, err, err_want)
                }
            }
            i += 1
        }
    }
}

function test_uint64_small_slice_length_panics() -> boolean {
    let mutable panicked: boolean = false
    defer function() {
        panicked = recover() != nil
    }()
    let b: [byte; 8] = [1, 2, 3, 4, 5, 6, 7, 8]
    little_endian.uint64(b[..<4])
    return false
}

function test_put_uint64_small_slice_length_panics() -> boolean {
    let mutable panicked: boolean = false
    defer function() {
        panicked = recover() != nil
    }()
    let b = ([byte; 8])::zero()
    little_endian.put_uint64(b[..<4], 0x0102030405060708)
    return false
}

export function test_byte_order(mutable t: &testing::T) {
    interface ByteOrder extends ByteOrder, AppendByteOrder {}
    let mutable buf = ([byte])::with_length(8)
    for order in [little_endian, big_endian] {
        const OFFSET = 3
        for value in [
            0x0000000000000000, 0x0123456789abcdef, 0xfedcba9876543210, 0xffffffffffffffff,
            0xaaaaaaaaaaaaaaaa, math::float64bits(math::PI), math::float64bits(math::E)
        ] {
            let want16 = value as uint16
            order.put_uint16(buf[..<2], want16)
            {
                let got = order.uint16(buf[..<2])
                if got != want16 {
                    t.common.errorf("PutUint16: Uint16 = %v, want %v", got, want16)
                }
            }
            buf = order.append_uint16(buf[..<OFFSET], want16)
            {
                let got = order.uint16(buf[OFFSET..])
                if got != want16 {
                    t.common.errorf("AppendUint16: Uint16 = %v, want %v", got, want16)
                }
            }
            if buf.length() != OFFSET + 2 {
                t.common.errorf("AppendUint16: len(buf) = %d, want %d", buf.length(), OFFSET + 2)
            }
            let want32 = value as uint32
            order.put_uint32(buf[..<4], want32)
            {
                let got = order.uint32(buf[..<4])
                if got != want32 {
                    t.common.errorf("PutUint32: Uint32 = %v, want %v", got, want32)
                }
            }
            buf = order.append_uint32(buf[..<OFFSET], want32)
            {
                let got = order.uint32(buf[OFFSET..])
                if got != want32 {
                    t.common.errorf("AppendUint32: Uint32 = %v, want %v", got, want32)
                }
            }
            if buf.length() != OFFSET + 4 {
                t.common.errorf("AppendUint32: len(buf) = %d, want %d", buf.length(), OFFSET + 4)
            }
            let want64 = value as uint64
            order.put_uint64(buf[..<8], want64)
            {
                let got = order.uint64(buf[..<8])
                if got != want64 {
                    t.common.errorf("PutUint64: Uint64 = %v, want %v", got, want64)
                }
            }
            buf = order.append_uint64(buf[..<OFFSET], want64)
            {
                let got = order.uint64(buf[OFFSET..])
                if got != want64 {
                    t.common.errorf("AppendUint64: Uint64 = %v, want %v", got, want64)
                }
            }
            if buf.length() != OFFSET + 8 {
                t.common.errorf("AppendUint64: len(buf) = %d, want %d", buf.length(), OFFSET + 8)
            }
        }
    }
}

export function test_early_bounds_checks(mutable t: &testing::T) {
    if test_uint64_small_slice_length_panics() != true {
        t.common.errorf("binary.LittleEndian.Uint64 expected to panic for small slices, but didn't")
    }
    if test_put_uint64_small_slice_length_panics() != true {
        t.common.errorf("binary.LittleEndian.PutUint64 expected to panic for small slices, but didn't")
    }
}

export function test_read_invalid_destination(t: &testing::T) {
    test_read_invalid_destination_inner(t, big_endian)
    test_read_invalid_destination_inner(t, little_endian)
}

function test_read_invalid_destination_inner(mutable t: &testing::T, order: ByteOrder) {
    let destinations: [any] = [
        0 as int8, 0 as int16, 0 as int32, 0 as int64, 0 as uint8, 0 as uint16, 0 as uint32,
        0 as uint64, false as boolean
    ]
    for dst in destinations {
        let err = read(bytes::new_reader([1, 2, 3, 4, 5, 6, 7, 8]), order, dst)
        let want = fmt::sprintf("binary.Read: invalid type %T", dst)
        if err == nil or err.error() != want {
            t.common.fatalf("for type %T: got %q; want %q", dst, err, want)
        }
    }
}

export function test_no_fixed_size(mutable t: &testing::T) {
    struct Person {
        export age: integer,
        export weight: float,
        export height: float,
    }
    let mutable person = Person { age: 27, weight: 67.3, height: 177.8 }
    for enc in encoders {
        t.run(enc.name, function(mutable t: &testing::T) {
            let (_, err) = enc.fn(little_endian, &person)
            if err == nil {
                t.common.fatalf("binary.%s: unexpected success as size of type *binary.Person is not fixed", enc.name)
            }
            let errs = fmt::sprintf("binary.%s: some values are not fixed-sized in type *binary.Person", enc.name)
            if err.error() != errs {
                t.common.fatalf("got %q, want %q", err, errs)
            }
        })
    }
}

export function test_append_allocs(mutable t: &testing::T) {
    if asan::ENABLED {
        t.common.skip("test allocates more with -asan; see #70079")
    }
    let buf = ([byte])::with_capacity(size(&s))
    let mutable err: Error = nil
    let allocs = testing::allocs_per_run(1, function() {
        (_, err) = append(buf, little_endian, &s)
    })
    if err != nil {
        t.common.fatal("Append failed:", err)
    }
    if allocs != 0 {
        t.common.fatalf("Append allocated %v times instead of not allocating at all", allocs)
    }
}

let sizable_types: [any] = [
    false as boolean, 0 as int8, 0 as int16, 0 as int32, 0 as int64, 0 as uint8, 0 as uint16,
    0 as uint32, 0 as uint64, 0 as float32, 0 as float, 0 as complex32, 0 as complex64,
    Struct {}, &Struct {}, [], nil as [Struct], ([Struct; 1])::zero()
]

export function test_size_allocs(mutable t: &testing::T) {
    if asan::ENABLED {
        t.common.skip("test allocates more with -asan; see #70079")
    }
    for data in sizable_types {
        t.run(fmt::sprintf("%T", data), function(mutable t: &testing::T) {
            let allocs = testing::allocs_per_run(10, function() {
                _ = size(data)
            })
            if allocs != 0 {
                t.common.fatalf("Expected no allocations, got %v", allocs)
            }
        })
    }
}

struct ByteSliceReader {
    remain: [byte],
}

export function (mutable br: &ByteSliceReader).read(p: [byte]) -> (integer, Error) {
    let n = p.copy_from(br.remain)
    br.remain = br.remain[n..]
    return (n, nil)
}

export function benchmark_read_slice1000_int32s(mutable b: &testing::B) {
    let mutable bsr = &ByteSliceReader {}
    let slice = ([int32])::with_length(1000)
    let buf = ([byte])::with_length(slice.length() * 4)
    b.set_bytes(buf.length() as int64)
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            bsr.remain = buf
            read(bsr, big_endian, slice)
            i += 1
        }
    }
}

export function benchmark_read_struct(mutable b: &testing::B) {
    let mutable bsr = &ByteSliceReader {}
    let mutable buf = bytes::Buffer {}
    write(&buf, big_endian, &s)
    b.set_bytes(data_size(reflect::value_of(s)) as int64)
    let mutable t = s
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            bsr.remain = buf.bytes()
            read(bsr, big_endian, &t)
            i += 1
        }
    }
    b.stop_timer()
    if b.n > 0 and not reflect::deep_equal(s, t) {
        b.common.fatalf("struct doesn't match:\ngot  %v;\nwant %v", t, s)
    }
}

export function benchmark_write_struct(mutable b: &testing::B) {
    b.set_bytes(size(&s) as int64)
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            write(io::discard, big_endian, &s)
            i += 1
        }
    }
}

export function benchmark_append_struct(mutable b: &testing::B) {
    let buf = ([byte])::with_capacity(size(&s))
    b.set_bytes(buf.capacity() as int64)
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            encode(buf, big_endian, &s)
            i += 1
        }
    }
}

export function benchmark_write_slice1000_structs(mutable b: &testing::B) {
    let slice = ([Struct])::with_length(1000)
    let mutable buf = &bytes::Buffer {}
    let w: io::Writer = buf
    b.set_bytes(size(slice) as int64)
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            buf.reset()
            write(w, big_endian, slice)
            i += 1
        }
    }
    b.stop_timer()
}

export function benchmark_append_slice1000_structs(mutable b: &testing::B) {
    let slice = ([Struct])::with_length(1000)
    let buf = ([byte])::with_capacity(size(slice))
    b.set_bytes(buf.capacity() as int64)
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            append(buf, big_endian, slice)
            i += 1
        }
    }
    b.stop_timer()
}

export function benchmark_read_slice1000_structs(mutable b: &testing::B) {
    let mutable bsr = &ByteSliceReader {}
    let slice = ([Struct])::with_length(1000)
    let buf = ([byte])::with_length(size(slice))
    b.set_bytes(buf.length() as int64)
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            bsr.remain = buf
            read(bsr, big_endian, slice)
            i += 1
        }
    }
}

export function benchmark_read_ints(mutable b: &testing::B) {
    let mutable ls = Struct {}
    let mutable bsr = &ByteSliceReader {}
    let r: io::Reader = bsr
    b.set_bytes(2 * (1 + 2 + 4 + 8))
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            bsr.remain = big
            read(r, big_endian, &ls.int8)
            read(r, big_endian, &ls.int16)
            read(r, big_endian, &ls.int32)
            read(r, big_endian, &ls.int64)
            read(r, big_endian, &ls.uint8)
            read(r, big_endian, &ls.uint16)
            read(r, big_endian, &ls.uint32)
            read(r, big_endian, &ls.uint64)
            i += 1
        }
    }
    b.stop_timer()
    let mutable want = s
    want.float32 = 0
    want.float64 = 0
    want.complex64 = 0
    want.complex128 = 0
    want.array = [0, 0, 0, 0]
    want.bool = false
    want.bool_array = [false, false, false, false]
    if b.n > 0 and not reflect::deep_equal(ls, want) {
        b.common.fatalf("struct doesn't match:\ngot  %v;\nwant %v", ls, want)
    }
}

export function benchmark_write_ints(mutable b: &testing::B) {
    let mutable buf = &bytes::Buffer {}
    let w: io::Writer = buf
    b.set_bytes(2 * (1 + 2 + 4 + 8))
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            buf.reset()
            write(w, big_endian, s.int8)
            write(w, big_endian, s.int16)
            write(w, big_endian, s.int32)
            write(w, big_endian, s.int64)
            write(w, big_endian, s.uint8)
            write(w, big_endian, s.uint16)
            write(w, big_endian, s.uint32)
            write(w, big_endian, s.uint64)
            i += 1
        }
    }
    b.stop_timer()
    if b.n > 0 and not bytes::equal(buf.bytes(), big[..<30]) {
        b.common.fatalf("first half doesn't match: %x %x", buf.bytes(), big[..<30])
    }
}

export function benchmark_append_ints(mutable b: &testing::B) {
    let mutable buf = ([byte])::with_capacity(256)
    b.set_bytes(2 * (1 + 2 + 4 + 8))
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            buf = buf[..<0]
            (buf, _) = append(buf, big_endian, s.int8)
            (buf, _) = append(buf, big_endian, s.int16)
            (buf, _) = append(buf, big_endian, s.int32)
            (buf, _) = append(buf, big_endian, s.int64)
            (buf, _) = append(buf, big_endian, s.uint8)
            (buf, _) = append(buf, big_endian, s.uint16)
            (buf, _) = append(buf, big_endian, s.uint32)
            (buf, _) = append(buf, big_endian, s.uint64)
            i += 1
        }
    }
    b.stop_timer()
    if b.n > 0 and not bytes::equal(buf, big[..<30]) {
        b.common.fatalf("first half doesn't match: %x %x", buf, big[..<30])
    }
}

export function benchmark_write_slice1000_int32s(mutable b: &testing::B) {
    let slice = ([int32])::with_length(1000)
    let mutable buf = &bytes::Buffer {}
    let w: io::Writer = buf
    b.set_bytes(4 * 1000)
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            buf.reset()
            write(w, big_endian, slice)
            i += 1
        }
    }
    b.stop_timer()
}

export function benchmark_append_slice1000_int32s(mutable b: &testing::B) {
    let slice = ([int32])::with_length(1000)
    let buf = ([byte])::with_capacity(size(slice))
    b.set_bytes(buf.capacity() as int64)
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            append(buf, big_endian, slice)
            i += 1
        }
    }
    b.stop_timer()
}

export function benchmark_put_uint16(mutable b: &testing::B) {
    b.set_bytes(2)
    {
        let mutable i = 0
        while i < b.n {
            big_endian.put_uint16(putbuf[..<2], i as uint16)
            i += 1
        }
    }
}

export function benchmark_append_uint16(mutable b: &testing::B) {
    b.set_bytes(2)
    {
        let mutable i = 0
        while i < b.n {
            putbuf = big_endian.append_uint16(putbuf[..<0], i as uint16)
            i += 1
        }
    }
}

export function benchmark_put_uint32(mutable b: &testing::B) {
    b.set_bytes(4)
    {
        let mutable i = 0
        while i < b.n {
            big_endian.put_uint32(putbuf[..<4], i as uint32)
            i += 1
        }
    }
}

export function benchmark_append_uint32(mutable b: &testing::B) {
    b.set_bytes(4)
    {
        let mutable i = 0
        while i < b.n {
            putbuf = big_endian.append_uint32(putbuf[..<0], i as uint32)
            i += 1
        }
    }
}

export function benchmark_put_uint64(mutable b: &testing::B) {
    b.set_bytes(8)
    {
        let mutable i = 0
        while i < b.n {
            big_endian.put_uint64(putbuf[..<8], i as uint64)
            i += 1
        }
    }
}

export function benchmark_append_uint64(mutable b: &testing::B) {
    b.set_bytes(8)
    {
        let mutable i = 0
        while i < b.n {
            putbuf = big_endian.append_uint64(putbuf[..<0], i as uint64)
            i += 1
        }
    }
}

export function benchmark_little_endian_put_uint16(mutable b: &testing::B) {
    b.set_bytes(2)
    {
        let mutable i = 0
        while i < b.n {
            little_endian.put_uint16(putbuf[..<2], i as uint16)
            i += 1
        }
    }
}

export function benchmark_little_endian_append_uint16(mutable b: &testing::B) {
    b.set_bytes(2)
    {
        let mutable i = 0
        while i < b.n {
            putbuf = little_endian.append_uint16(putbuf[..<0], i as uint16)
            i += 1
        }
    }
}

export function benchmark_little_endian_put_uint32(mutable b: &testing::B) {
    b.set_bytes(4)
    {
        let mutable i = 0
        while i < b.n {
            little_endian.put_uint32(putbuf[..<4], i as uint32)
            i += 1
        }
    }
}

export function benchmark_little_endian_append_uint32(mutable b: &testing::B) {
    b.set_bytes(4)
    {
        let mutable i = 0
        while i < b.n {
            putbuf = little_endian.append_uint32(putbuf[..<0], i as uint32)
            i += 1
        }
    }
}

export function benchmark_little_endian_put_uint64(mutable b: &testing::B) {
    b.set_bytes(8)
    {
        let mutable i = 0
        while i < b.n {
            little_endian.put_uint64(putbuf[..<8], i as uint64)
            i += 1
        }
    }
}

export function benchmark_little_endian_append_uint64(mutable b: &testing::B) {
    b.set_bytes(8)
    {
        let mutable i = 0
        while i < b.n {
            putbuf = little_endian.append_uint64(putbuf[..<0], i as uint64)
            i += 1
        }
    }
}

export function benchmark_read_floats(mutable b: &testing::B) {
    let mutable ls = Struct {}
    let mutable bsr = &ByteSliceReader {}
    let r: io::Reader = bsr
    b.set_bytes(4 + 8)
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            bsr.remain = big[30..]
            read(r, big_endian, &ls.float32)
            read(r, big_endian, &ls.float64)
            i += 1
        }
    }
    b.stop_timer()
    let mutable want = s
    want.int8 = 0
    want.int16 = 0
    want.int32 = 0
    want.int64 = 0
    want.uint8 = 0
    want.uint16 = 0
    want.uint32 = 0
    want.uint64 = 0
    want.complex64 = 0
    want.complex128 = 0
    want.array = [0, 0, 0, 0]
    want.bool = false
    want.bool_array = [false, false, false, false]
    if b.n > 0 and not reflect::deep_equal(ls, want) {
        b.common.fatalf("struct doesn't match:\ngot  %v;\nwant %v", ls, want)
    }
}

export function benchmark_write_floats(mutable b: &testing::B) {
    let mutable buf = &bytes::Buffer {}
    let w: io::Writer = buf
    b.set_bytes(4 + 8)
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            buf.reset()
            write(w, big_endian, s.float32)
            write(w, big_endian, s.float64)
            i += 1
        }
    }
    b.stop_timer()
    if b.n > 0 and not bytes::equal(buf.bytes(), big[30..<30 + 4 + 8]) {
        b.common.fatalf("first half doesn't match: %x %x", buf.bytes(), big[30..<30 + 4 + 8])
    }
}

export function benchmark_read_slice1000_float32s(mutable b: &testing::B) {
    let mutable bsr = &ByteSliceReader {}
    let slice = ([float32])::with_length(1000)
    let buf = ([byte])::with_length(slice.length() * 4)
    b.set_bytes(buf.length() as int64)
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            bsr.remain = buf
            read(bsr, big_endian, slice)
            i += 1
        }
    }
}

export function benchmark_write_slice1000_float32s(mutable b: &testing::B) {
    let slice = ([float32])::with_length(1000)
    let mutable buf = &bytes::Buffer {}
    let w: io::Writer = buf
    b.set_bytes(4 * 1000)
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            buf.reset()
            write(w, big_endian, slice)
            i += 1
        }
    }
    b.stop_timer()
}

export function benchmark_read_slice1000_uint8s(mutable b: &testing::B) {
    let mutable bsr = &ByteSliceReader {}
    let slice = ([uint8])::with_length(1000)
    let buf = ([byte])::with_length(slice.length())
    b.set_bytes(buf.length() as int64)
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            bsr.remain = buf
            read(bsr, big_endian, slice)
            i += 1
        }
    }
}

export function benchmark_write_slice1000_uint8s(mutable b: &testing::B) {
    let slice = ([uint8])::with_length(1000)
    let mutable buf = &bytes::Buffer {}
    let w: io::Writer = buf
    b.set_bytes(1000)
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            buf.reset()
            write(w, big_endian, slice)
            i += 1
        }
    }
}

export function benchmark_size(mutable b: &testing::B) {
    for data in sizable_types {
        b.run(fmt::sprintf("%T", data), function(b: &testing::B) {
            for _ in 0..<b.n {
                _ = size(data)
            }
        })
    }
}

export function test_native_endian(mutable t: &testing::T) {
    const VAL = 0x12345678
    let mutable i = VAL as uint32
    let s = unsafe::slice((&i) as unsafe::Pointer as &byte, unsafe::sizeof(i))
    {
        let v = native_endian.little_endian.uint32(s)
        if v != VAL {
            t.common.errorf("NativeEndian.Uint32 returned %#x, expected %#x", v, VAL)
        }
    }
}
