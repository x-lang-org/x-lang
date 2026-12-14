// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/database/sql/convert_test.go
module sql

import database.sql.driver
import fmt
import internal.asan
import reflect
import runtime
import strings
import sync
import testing
import time
import uuid

let some_time = time::unix(123, 0)

let mutable answer: int64 = 42

type UserDefined = float

type UserDefinedSlice = [integer]

type UserDefinedString = string

struct ConversionTest {
    s: any,
    d: any,
    wantint: int64,
    wantuint: uint64,
    wantstr: string,
    wantbytes: [byte],
    wantraw: RawBytes,
    wantf32: float32,
    wantf64: float,
    wanttime: time::Time,
    wantbool: boolean,
    wantuuid: uuid::UUID,
    wanterr: string,
    wantiface: any,
    wantptr: &int64,
    wantnil: boolean,
    wantusrdef: UserDefined,
    wantusrstr: UserDefinedString,
}

let mutable scanstr: string = ""

let mutable scanbytes: [byte] = nil

let mutable scanraw: RawBytes = nil

let mutable scanint: integer = 0

let mutable scanuint8: uint8 = 0

let mutable scanuint16: uint16 = 0

let mutable scanbool: boolean = false

let mutable scanf32: float32 = 0.0

let mutable scanf64: float = 0.0

let mutable scantime = time::Time {}

let mutable scanuuid: uuid::UUID = uuid::UUID::zero()

let mutable scanptr: &int64 = nil

let mutable scaniface: any = nil

function conversion_tests() -> [ConversionTest] {
    return [
        ConversionTest { s: "foo", d: &scanstr, wantstr: "foo" },
        ConversionTest { s: 123, d: &scanint, wantint: 123 },
        ConversionTest { s: some_time, d: &scantime, wanttime: some_time },
        ConversionTest { s: "string", d: &scanstr, wantstr: "string" },
        ConversionTest { s: "byteslice" as [byte], d: &scanstr, wantstr: "byteslice" },
        ConversionTest { s: 123, d: &scanstr, wantstr: "123" },
        ConversionTest { s: 123 as int8, d: &scanstr, wantstr: "123" },
        ConversionTest { s: 123 as int64, d: &scanstr, wantstr: "123" },
        ConversionTest { s: 123 as uint8, d: &scanstr, wantstr: "123" },
        ConversionTest { s: 123 as uint16, d: &scanstr, wantstr: "123" },
        ConversionTest { s: 123 as uint32, d: &scanstr, wantstr: "123" },
        ConversionTest { s: 123 as uint64, d: &scanstr, wantstr: "123" },
        ConversionTest { s: 1.5, d: &scanstr, wantstr: "1.5" },
        ConversionTest { s: time::unix(1, 0).utc(), d: &scanstr, wantstr: "1970-01-01T00:00:01Z" },
        ConversionTest { s: time::unix(1453874597, 0).in(time::fixed_zone("here", -3600 * 8)), d: &scanstr, wantstr: "2016-01-26T22:03:17-08:00" },
        ConversionTest { s: time::unix(1, 2).utc(), d: &scanstr, wantstr: "1970-01-01T00:00:01.000000002Z" },
        ConversionTest { s: time::Time {}, d: &scanstr, wantstr: "0001-01-01T00:00:00Z" },
        ConversionTest { s: time::unix(1, 2).utc(), d: &scanbytes, wantbytes: "1970-01-01T00:00:01.000000002Z" as [byte] },
        ConversionTest { s: time::unix(1, 2).utc(), d: &scaniface, wantiface: time::unix(1, 2).utc() },
        ConversionTest { s: nil, d: &scanbytes, wantbytes: nil },
        ConversionTest { s: "string", d: &scanbytes, wantbytes: "string" as [byte] },
        ConversionTest { s: "byteslice" as [byte], d: &scanbytes, wantbytes: "byteslice" as [byte] },
        ConversionTest { s: 123, d: &scanbytes, wantbytes: "123" as [byte] },
        ConversionTest { s: 123 as int8, d: &scanbytes, wantbytes: "123" as [byte] },
        ConversionTest { s: 123 as int64, d: &scanbytes, wantbytes: "123" as [byte] },
        ConversionTest { s: 123 as uint8, d: &scanbytes, wantbytes: "123" as [byte] },
        ConversionTest { s: 123 as uint16, d: &scanbytes, wantbytes: "123" as [byte] },
        ConversionTest { s: 123 as uint32, d: &scanbytes, wantbytes: "123" as [byte] },
        ConversionTest { s: 123 as uint64, d: &scanbytes, wantbytes: "123" as [byte] },
        ConversionTest { s: 1.5, d: &scanbytes, wantbytes: "1.5" as [byte] },
        ConversionTest { s: nil, d: &scanraw, wantraw: nil },
        ConversionTest { s: "byteslice" as [byte], d: &scanraw, wantraw: "byteslice" as RawBytes },
        ConversionTest { s: "string", d: &scanraw, wantraw: "string" as RawBytes },
        ConversionTest { s: 123, d: &scanraw, wantraw: "123" as RawBytes },
        ConversionTest { s: 123 as int8, d: &scanraw, wantraw: "123" as RawBytes },
        ConversionTest { s: 123 as int64, d: &scanraw, wantraw: "123" as RawBytes },
        ConversionTest { s: 123 as uint8, d: &scanraw, wantraw: "123" as RawBytes },
        ConversionTest { s: 123 as uint16, d: &scanraw, wantraw: "123" as RawBytes },
        ConversionTest { s: 123 as uint32, d: &scanraw, wantraw: "123" as RawBytes },
        ConversionTest { s: 123 as uint64, d: &scanraw, wantraw: "123" as RawBytes },
        ConversionTest { s: 1.5, d: &scanraw, wantraw: "1.5" as RawBytes },
        ConversionTest { s: time::unix(2, 5).utc(), d: &scanraw, wantraw: "1970-01-01T00:00:02.000000005Z" as RawBytes },
        ConversionTest { s: "255", d: &scanuint8, wantuint: 255 },
        ConversionTest { s: "256", d: &scanuint8, wanterr: "converting driver.Value type string (\"256\") to a uint8: value out of range" },
        ConversionTest { s: "256", d: &scanuint16, wantuint: 256 },
        ConversionTest { s: "-1", d: &scanint, wantint: -1 },
        ConversionTest { s: "foo", d: &scanint, wanterr: "converting driver.Value type string (\"foo\") to a int: invalid syntax" },
        ConversionTest { s: 5 as int64, d: &scanuint8, wantuint: 5 },
        ConversionTest { s: 256 as int64, d: &scanuint8, wanterr: "converting driver.Value type int64 (\"256\") to a uint8: value out of range" },
        ConversionTest { s: 256 as int64, d: &scanuint16, wantuint: 256 },
        ConversionTest { s: 65536 as int64, d: &scanuint16, wanterr: "converting driver.Value type int64 (\"65536\") to a uint16: value out of range" },
        ConversionTest { s: true, d: &scanbool, wantbool: true },
        ConversionTest { s: "True", d: &scanbool, wantbool: true },
        ConversionTest { s: "TRUE", d: &scanbool, wantbool: true },
        ConversionTest { s: "1", d: &scanbool, wantbool: true },
        ConversionTest { s: 1, d: &scanbool, wantbool: true },
        ConversionTest { s: 1 as int64, d: &scanbool, wantbool: true },
        ConversionTest { s: 1 as uint16, d: &scanbool, wantbool: true },
        ConversionTest { s: false, d: &scanbool, wantbool: false },
        ConversionTest { s: "false", d: &scanbool, wantbool: false },
        ConversionTest { s: "FALSE", d: &scanbool, wantbool: false },
        ConversionTest { s: "0", d: &scanbool, wantbool: false },
        ConversionTest { s: 0, d: &scanbool, wantbool: false },
        ConversionTest { s: 0 as int64, d: &scanbool, wantbool: false },
        ConversionTest { s: 0 as uint16, d: &scanbool, wantbool: false },
        ConversionTest { s: "yup", d: &scanbool, wanterr: "sql/driver: couldn't convert \"yup\" into type bool" },
        ConversionTest { s: 2, d: &scanbool, wanterr: "sql/driver: couldn't convert 2 into type bool" },
        ConversionTest { s: 1.5 as float, d: &scanf64, wantf64: 1.5 as float },
        ConversionTest { s: 1 as int64, d: &scanf64, wantf64: 1 as float },
        ConversionTest { s: 1.5 as float, d: &scanf32, wantf32: 1.5 as float32 },
        ConversionTest { s: "1.5", d: &scanf32, wantf32: 1.5 as float32 },
        ConversionTest { s: "1.5", d: &scanf64, wantf64: 1.5 as float },
        ConversionTest { s: "97b6a4e0-5323-43e9-82c8-88110d6686d6", d: &scanuuid, wantuuid: uuid::must_parse("97b6a4e0-5323-43e9-82c8-88110d6686d6") },
        ConversionTest { s: "97B6A4E0-5323-43E9-82C8-88110D6686D6", d: &scanuuid, wantuuid: uuid::must_parse("97b6a4e0-5323-43e9-82c8-88110d6686d6") },
        ConversionTest { s: "x", d: &scanuuid, wanterr: "converting driver.Value type string (\"x\") to a UUID: invalid uuid" },
        ConversionTest { s: "97b6a4e0-5323-43e9-82c8-88110d6686d6" as [byte], d: &scanuuid, wantuuid: uuid::must_parse("97b6a4e0-5323-43e9-82c8-88110d6686d6") },
        ConversionTest { s: "97B6A4E0-5323-43E9-82C8-88110D6686D6" as [byte], d: &scanuuid, wantuuid: uuid::must_parse("97b6a4e0-5323-43e9-82c8-88110d6686d6") },
        ConversionTest { s: [0x97, 0xb6, 0xa4, 0xe0, 0x53, 0x23, 0x43, 0xe9, 0x82, 0xc8, 0x88, 0x11, 0x0d, 0x66, 0x86, 0xd6], d: &scanuuid, wantuuid: uuid::must_parse("97b6a4e0-5323-43e9-82c8-88110d6686d6") },
        ConversionTest { s: "x" as [byte], d: &scanuuid, wanterr: "converting driver.Value type []byte (\"x\") to a UUID: invalid uuid" },
        ConversionTest { s: nil as any, d: &scanptr, wantnil: true },
        ConversionTest { s: 42 as int64, d: &scanptr, wantptr: &answer },
        ConversionTest { s: 1.5 as float, d: &scaniface, wantiface: 1.5 as float },
        ConversionTest { s: 1 as int64, d: &scaniface, wantiface: 1 as int64 },
        ConversionTest { s: "str", d: &scaniface, wantiface: "str" },
        ConversionTest { s: "byteslice" as [byte], d: &scaniface, wantiface: "byteslice" as [byte] },
        ConversionTest { s: true, d: &scaniface, wantiface: true },
        ConversionTest { s: nil, d: &scaniface },
        ConversionTest { s: nil as [byte], d: &scaniface, wantiface: nil as [byte] },
        ConversionTest { s: 1.5, d: &UserDefined::zero(), wantusrdef: 1.5 },
        ConversionTest { s: 123 as int64, d: &UserDefined::zero(), wantusrdef: 123 },
        ConversionTest { s: "1.5", d: &UserDefined::zero(), wantusrdef: 1.5 },
        ConversionTest { s: [1, 2, 3], d: &UserDefinedSlice::zero(), wanterr: "unsupported Scan, storing driver.Value type []uint8 into type *sql.userDefinedSlice" },
        ConversionTest { s: "str", d: &UserDefinedString::zero(), wantusrstr: "str" },
        ConversionTest { s: complex(1, 2), d: &scanstr, wanterr: "unsupported Scan, storing driver.Value type complex128 into type *string" }
    ]
}

function int_ptr_value(intptr: any) -> any {
    return reflect::indirect(reflect::indirect(reflect::value_of(intptr))).int()
}

function int_value(intptr: any) -> int64 {
    return reflect::indirect(reflect::value_of(intptr)).int()
}

function uint_value(intptr: any) -> uint64 {
    return reflect::indirect(reflect::value_of(intptr)).uint()
}

function float64_value(ptr: any) -> float {
    return *assert_as<&float>(ptr)
}

function float32_value(ptr: any) -> float32 {
    return *assert_as<&float32>(ptr)
}

function time_value(ptr: any) -> time::Time {
    return *assert_as<&time::Time>(ptr)
}

function uuid_value(ptr: any) -> uuid::UUID {
    return *assert_as<&uuid::UUID>(ptr)
}

export function test_conversions(mutable t: &testing::T) {
    for (n, ct) in conversion_tests() {
        let err = convert_assign_inner(ct.d, ct.s)
        let mutable errstr = ""
        if err != nil {
            errstr = err.error()
        }
        let errf = function(format: string, args: [any]...) {
            let base = fmt::sprintf("convertAssign #%d: for %v (%T) -> %T, ", n, ct.s, ct.s, ct.d)
            t.common.errorf(base + format, args...)
        }
        if errstr != ct.wanterr {
            errf("got error %q, want error %q", errstr, ct.wanterr)
        }
        if ct.wantstr != "" and ct.wantstr != scanstr {
            errf("want string %q, got %q", ct.wantstr, scanstr)
        }
        if ct.wantbytes != nil and ct.wantbytes as string != scanbytes as string {
            errf("want byte %q, got %q", ct.wantbytes, scanbytes)
        }
        if ct.wantraw != nil and ct.wantraw as string != scanraw as string {
            errf("want RawBytes %q, got %q", ct.wantraw, scanraw)
        }
        if ct.wantint != 0 and ct.wantint != int_value(ct.d) {
            errf("want int %d, got %d", ct.wantint, int_value(ct.d))
        }
        if ct.wantuint != 0 and ct.wantuint != uint_value(ct.d) {
            errf("want uint %d, got %d", ct.wantuint, uint_value(ct.d))
        }
        if ct.wantf32 != 0 and ct.wantf32 != float32_value(ct.d) {
            errf("want float32 %v, got %v", ct.wantf32, float32_value(ct.d))
        }
        if ct.wantf64 != 0 and ct.wantf64 != float64_value(ct.d) {
            errf("want float32 %v, got %v", ct.wantf64, float64_value(ct.d))
        }
        {
            let (bp, bool_test) = try_as<&boolean>(ct.d)
            if bool_test and *bp != ct.wantbool and ct.wanterr == "" {
                errf("want bool %v, got %v", ct.wantbool, *bp)
            }
        }
        if not ct.wanttime.is_zero() and not ct.wanttime.equal(time_value(ct.d)) {
            errf("want time %v, got %v", ct.wanttime, time_value(ct.d))
        }
        if ct.wantuuid != uuid::UUID::zero() and ct.wantuuid != uuid_value(ct.d) {
            errf("want uuid %v, got %v", ct.wantuuid, uuid_value(ct.d))
        }
        if ct.wantnil and *assert_as<&&int64>(ct.d) != nil {
            errf("want nil, got %v", int_ptr_value(ct.d))
        }
        if ct.wantptr != nil {
            if *assert_as<&&int64>(ct.d) == nil {
                errf("want pointer to %v, got nil", *ct.wantptr)
            } else if *ct.wantptr != int_ptr_value(ct.d) {
                errf("want pointer to %v, got %v", *ct.wantptr, int_ptr_value(ct.d))
            }
        }
        {
            let (ifptr, ok) = try_as<&any>(ct.d)
            if ok {
                if not reflect::deep_equal(ct.wantiface, scaniface) {
                    errf("want interface %#v, got %#v", ct.wantiface, scaniface)
                    continue
                }
                {
                    let (mutable src_bytes, ok) = try_as<[byte]>(ct.s)
                    if ok {
                        let mutable dst_bytes = assert_as<[byte]>(*ifptr)
                        if src_bytes.length() > 0 and &dst_bytes[0] == &src_bytes[0] {
                            errf("copy into interface{} didn't copy []byte data")
                        }
                    }
                }
            }
        }
        if ct.wantusrdef != 0 and ct.wantusrdef != *assert_as<&UserDefined>(ct.d) {
            errf("want userDefined %f, got %f", ct.wantusrdef, *assert_as<&UserDefined>(ct.d))
        }
        if ct.wantusrstr.length() != 0 and ct.wantusrstr != *assert_as<&UserDefinedString>(ct.d) {
            errf("want userDefined %q, got %q", ct.wantusrstr, *assert_as<&UserDefinedString>(ct.d))
        }
    }
}

export function test_null_string(mutable t: &testing::T) {
    let mutable ns = NullString {}
    convert_assign_inner(&ns, "foo" as [byte])
    if not ns.valid {
        t.common.errorf("expecting not null")
    }
    if ns.string != "foo" {
        t.common.errorf("expecting foo; got %q", ns.string)
    }
    convert_assign_inner(&ns, nil)
    if ns.valid {
        t.common.errorf("expecting null on nil")
    }
    if ns.string != "" {
        t.common.errorf("expecting blank on nil; got %q", ns.string)
    }
}

struct ValueConverterTest {
    c: driver::ValueConverter,
    in: any,
    out: any,
    err: string,
}

let value_converter_tests: [ValueConverterTest] = [ValueConverterTest {
    c: driver::default_parameter_converter,
    in: NullString { string: "hi", valid: true },
    out: "hi",
    err: "",
}, ValueConverterTest {
    c: driver::default_parameter_converter,
    in: NullString { string: "", valid: false },
    out: nil,
    err: "",
}]

export function test_value_converters(mutable t: &testing::T) {
    for (i, tt) in value_converter_tests {
        let (out, err) = tt.c.convert_value(tt.in)
        let mutable goterr = ""
        if err != nil {
            goterr = err.error()
        }
        if goterr != tt.err {
            t.common.errorf("test %d: %T(%T(%v)) error = %q; want error = %q", i, tt.c, tt.in, tt.in, goterr, tt.err)
        }
        if tt.err != "" {
            continue
        }
        if not reflect::deep_equal(out, tt.out) {
            t.common.errorf("test %d: %T(%T(%v)) = %v (%T); want %v (%T)", i, tt.c, tt.in, tt.in, out, out, tt.out, tt.out)
        }
    }
}

// Tests that assigning to RawBytes doesn't allocate (and also works).
export function test_raw_bytes_allocs(mutable t: &testing::T) {
    let tests: [struct { name: string, in: any, want: string }] = [
        struct { name: string, in: any, want: string } { name: "uint64", in: 12345678 as uint64, want: "12345678" },
        struct { name: string, in: any, want: string } { name: "uint32", in: 1234 as uint32, want: "1234" },
        struct { name: string, in: any, want: string } { name: "uint16", in: 12 as uint16, want: "12" },
        struct { name: string, in: any, want: string } { name: "uint8", in: 1 as uint8, want: "1" },
        struct { name: string, in: any, want: string } { name: "uint", in: 123 as uint, want: "123" },
        struct { name: string, in: any, want: string } { name: "int", in: 123 as integer, want: "123" },
        struct { name: string, in: any, want: string } { name: "int8", in: 1 as int8, want: "1" },
        struct { name: string, in: any, want: string } { name: "int16", in: 12 as int16, want: "12" },
        struct { name: string, in: any, want: string } { name: "int32", in: 1234 as int32, want: "1234" },
        struct { name: string, in: any, want: string } { name: "int64", in: 12345678 as int64, want: "12345678" },
        struct { name: string, in: any, want: string } { name: "float32", in: 1.5 as float32, want: "1.5" },
        struct { name: string, in: any, want: string } { name: "float64", in: 64 as float, want: "64" },
        struct { name: string, in: any, want: string } { name: "bool", in: false, want: "false" },
        struct { name: string, in: any, want: string } { name: "time", in: time::unix(2, 5).utc(), want: "1970-01-01T00:00:02.000000005Z" }
    ]
    if asan::ENABLED {
        t.common.skip("test allocates more with -asan; see #70079")
    }
    let mutable buf: RawBytes = nil
    let mutable rows = &Rows {}
    let test = function(name: string, in: any, want: string) {
        {
            let err = convert_assign_rows(&buf, in, rows)
            if err != nil {
                t.common.fatalf("%s: convertAssign = %v", name, err)
            }
        }
        let mutable match = buf.length() == want.length()
        if match {
            for (i, b) in buf {
                if want[i] != b {
                    match = false
                    break
                }
            }
        }
        if not match {
            t.common.fatalf("%s: got %q (len %d); want %q (len %d)", name, buf, buf.length(), want, want.length())
        }
    }
    let mutable n = testing::allocs_per_run(100, function() {
        for tt in tests {
            rows.raw = rows.raw[..<0]
            test(tt.name, tt.in, tt.want)
        }
    })
    let mutable measure_allocs = false
    when runtime::GOARCH is {
        "amd64" | "arm64" => {
            measure_allocs = runtime::COMPILER == "gc"
        }
    }
    if n > 0.5 and measure_allocs {
        t.common.fatalf("allocs = %v; want 0", n)
    }
    n = testing::allocs_per_run(100, function() {
        test("string", "foo", "foo")
    })
    if n > 1.5 and measure_allocs {
        t.common.fatalf("allocs = %v; want max 1", n)
    }
}

// https://golang.org/issues/13905
export function test_user_defined_bytes(mutable t: &testing::T) {
    type UserDefinedBytes = [byte]
    let mutable u: UserDefinedBytes = nil
    let mutable v = "foo" as [byte]
    convert_assign_inner(&u, v)
    if &u[0] == &v[0] {
        t.common.fatal("userDefinedBytes got potentially dirty driver memory")
    }
}

export type Valuer_V = string

export function (v: Valuer_V).value() -> (driver::Value, Error) {
    return (strings::to_upper(v as string), nil)
}

export type Valuer_P = string

export function (p: &Valuer_P).value() -> (driver::Value, Error) {
    if p == nil {
        return ("nil-to-str", nil)
    }
    return (strings::to_upper((*p) as string), nil)
}

export function test_driver_args(mutable t: &testing::T) {
    let nil_valuer_v_ptr: &Valuer_V = nil
    let nil_valuer_p_ptr: &Valuer_P = nil
    let nil_str_ptr: &string = nil
    let tests: [struct { args: [any], want: [driver::NamedValue] }] = [
        struct { args: [any], want: [driver::NamedValue] } { args: ["foo" as Valuer_V], want: [driver::NamedValue { ordinal: 1, value: "FOO" }] },
        struct { args: [any], want: [driver::NamedValue] } { args: [nil_valuer_v_ptr], want: [driver::NamedValue { ordinal: 1, value: nil }] },
        struct { args: [any], want: [driver::NamedValue] } { args: [nil_valuer_p_ptr], want: [driver::NamedValue { ordinal: 1, value: "nil-to-str" }] },
        struct { args: [any], want: [driver::NamedValue] } { args: ["plain-str"], want: [driver::NamedValue { ordinal: 1, value: "plain-str" }] },
        struct { args: [any], want: [driver::NamedValue] } { args: [nil_str_ptr], want: [driver::NamedValue { ordinal: 1, value: nil }] }
    ]
    for (i, tt) in tests {
        let ds = &DriverStmt { locker: &sync::Mutex {}, si: StubDriverStmt { err: nil } }
        let (got, err) = driver_args_conn_locked(nil, ds, tt.args)
        if err != nil {
            t.common.errorf("test[%d]: %v", i, err)
            continue
        }
        if not reflect::deep_equal(got, tt.want) {
            t.common.errorf("test[%d]: got %v, want %v", i, got, tt.want)
        }
    }
}

struct Dec {
    form: byte,
    neg: boolean,
    coefficient: [byte; 16],
    exponent: int32,
}

export function (d: Dec).decompose(buf: [byte]) -> (byte, boolean, [byte], int32) {
    let coef = ([byte])::with_length(16)
    coef.copy_from(d.coefficient[..])
    return (d.form, d.neg, coef, d.exponent)
}

export function (mutable d: &Dec).compose(form: byte, negative: boolean, coefficient: [byte], exponent: int32) -> Error {
    when form is {
        1 | 2 => {
            d.form = form
            d.neg = negative
            return nil
        }
        0 => {
        }
        _ => {
            return fmt::errorf("unknown form %d", form)
        }
    }
    d.form = form
    d.neg = negative
    d.exponent = exponent
    if coefficient.length() > 16 {
        return fmt::errorf("coefficient too large")
    }
    d.coefficient[..].copy_from(coefficient)
    return nil
}

struct DecFinite {
    neg: boolean,
    coefficient: [byte; 16],
    exponent: int32,
}

export function (d: DecFinite).decompose(buf: [byte]) -> (byte, boolean, [byte], int32) {
    let coef = ([byte])::with_length(16)
    coef.copy_from(d.coefficient[..])
    return (0, d.neg, coef, d.exponent)
}

export function (mutable d: &DecFinite).compose(form: byte, negative: boolean, coefficient: [byte], exponent: int32) -> Error {
    when form is {
        1 | 2 => {
            return fmt::errorf("unsupported form %d", form)
        }
        0 => {
        }
        _ => {
            return fmt::errorf("unknown form %d", form)
        }
    }
    d.neg = negative
    d.exponent = exponent
    if coefficient.length() > 16 {
        return fmt::errorf("coefficient too large")
    }
    d.coefficient[..].copy_from(coefficient)
    return nil
}

export function test_decimal(mutable t: &testing::T) {
    let list: [struct { name: string, in: DecimalDecompose, out: Dec, err: boolean }] = [struct { name: string, in: DecimalDecompose, out: Dec, err: boolean } { name: "same", in: Dec { exponent: -6 }, out: Dec { exponent: -6 } }, struct { name: string, in: DecimalDecompose, out: Dec, err: boolean } { name: "diff", in: DecFinite { exponent: -6 }, out: Dec { exponent: -6 } }, struct { name: string, in: DecimalDecompose, out: Dec, err: boolean } { name: "bad-form", in: Dec { form: 200 }, err: true }]
    for item in list {
        t.run(item.name, function(mutable t: &testing::T) {
            let mutable out = Dec {}
            let err = convert_assign_inner(&out, item.in)
            if item.err {
                if err == nil {
                    t.common.fatalf("unexpected nil error")
                }
                return
            }
            if err != nil {
                t.common.fatalf("unexpected error: %v", err)
            }
            if not reflect::deep_equal(out, item.out) {
                t.common.fatalf("got %#v want %#v", out, item.out)
            }
        })
    }
}

export function test_convert_assign_no_context(mutable t: &testing::T) {
    const WANT = 42
    let mutable got: int64 = 0
    {
        let err = convert_assign(driver::ScanContext {}, &got, WANT)
        if err != nil {
            t.common.fatalf("ConvertAssign: %v", err)
        }
    }
    if got != WANT as int64 {
        t.common.errorf("after ConvertAssign: got %v, want %v", got, WANT)
    }
}
