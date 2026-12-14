// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/database/sql/driver/types_test.go
module driver

import reflect
import testing
import time

struct ValueConverterTest {
    c: ValueConverter,
    in: any,
    out: any,
    err: string,
}

let mutable now = time::now()

let mutable answer: int64 = 42

type I = int64

type F = float

type B = boolean

type Bs = [byte]

type S = string

type T = time::Time

type Is = [integer]

let value_converter_tests: [ValueConverterTest] = [ValueConverterTest { c: bool_val, in: "true", out: true, err: "" }, ValueConverterTest { c: bool_val, in: "True", out: true, err: "" }, ValueConverterTest { c: bool_val, in: "t" as [byte], out: true, err: "" }, ValueConverterTest { c: bool_val, in: true, out: true, err: "" }, ValueConverterTest { c: bool_val, in: "1", out: true, err: "" }, ValueConverterTest { c: bool_val, in: 1, out: true, err: "" }, ValueConverterTest { c: bool_val, in: 1 as int64, out: true, err: "" }, ValueConverterTest { c: bool_val, in: 1 as uint16, out: true, err: "" }, ValueConverterTest { c: bool_val, in: "false", out: false, err: "" }, ValueConverterTest { c: bool_val, in: false, out: false, err: "" }, ValueConverterTest { c: bool_val, in: "0", out: false, err: "" }, ValueConverterTest { c: bool_val, in: 0, out: false, err: "" }, ValueConverterTest { c: bool_val, in: 0 as int64, out: false, err: "" }, ValueConverterTest { c: bool_val, in: 0 as uint16, out: false, err: "" }, ValueConverterTest { c: bool_val, in: "foo", err: "sql/driver: couldn't convert \"foo\" into type bool" }, ValueConverterTest { c: bool_val, in: 2, err: "sql/driver: couldn't convert 2 into type bool" }, ValueConverterTest { c: default_parameter_converter, in: now, out: now, err: "" }, ValueConverterTest { c: default_parameter_converter, in: nil as &int64, out: nil, err: "" }, ValueConverterTest { c: default_parameter_converter, in: &answer, out: answer, err: "" }, ValueConverterTest { c: default_parameter_converter, in: &now, out: now, err: "" }, ValueConverterTest { c: default_parameter_converter, in: 9 as I, out: 9 as int64, err: "" }, ValueConverterTest { c: default_parameter_converter, in: 0.1 as F, out: 0.1 as float, err: "" }, ValueConverterTest { c: default_parameter_converter, in: true as B, out: true, err: "" }, ValueConverterTest { c: default_parameter_converter, in: Bs { 1 }, out: ([byte]) { 1 }, err: "" }, ValueConverterTest { c: default_parameter_converter, in: "a" as S, out: "a", err: "" }, ValueConverterTest {
    c: default_parameter_converter,
    in: now as T,
    out: nil,
    err: "unsupported type driver.t, a struct",
}, ValueConverterTest {
    c: default_parameter_converter,
    in: Is { 1 },
    out: nil,
    err: "unsupported type driver.is, a slice of int",
}, ValueConverterTest { c: default_parameter_converter, in: Dec { exponent: -6 }, out: Dec { exponent: -6 }, err: "" }]

export function test_value_converters(mutable t: &testing::T) {
    for (i, tt) in value_converter_tests {
        let (out, err) = tt.c.convert_value(tt.in)
        let mutable goterr = ""
        if err != nil {
            goterr = err.error()
        }
        if goterr != tt.err {
            t.errorf("test %d: %T(%T(%v)) error = %q; want error = %q", i, tt.c, tt.in, tt.in, goterr, tt.err)
        }
        if tt.err != "" {
            continue
        }
        if not reflect::deep_equal(out, tt.out) {
            t.errorf("test %d: %T(%T(%v)) = %v (%T); want %v (%T)", i, tt.c, tt.in, tt.in, out, out, tt.out, tt.out)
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
