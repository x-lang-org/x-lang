// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/go/constant/example_test.go
module constant_test

import fmt
import go.constant
import go.token
import math
import slices

export function example_complex_numbers() {
    let ar = constant::make_float64(2.3)
    let ai = constant::make_imag(constant::make_int64(5))
    let a = constant::binary_op(ar, token::ADD, ai)
    let b = constant::make_uint64(11)
    let c = constant::binary_op(a, token::MUL, b)
    let (ar_1, mutable exact) = constant::float64_val(constant::real(c))
    if not exact {
        fmt::printf("Could not represent real part %s exactly as float64\n", constant::real(c))
    }
    let mutable ai_1: float = 0.0
    (ai, exact) = constant::float64_val(constant::imag(c))
    if not exact {
        fmt::printf("Could not represent imaginary part %s as exactly as float64\n", constant::imag(c))
    }
    let c_1 = complex(ar_1, ai_1)
    fmt::println("literal", 25.3 + 55i)
    fmt::println("go/constant", c)
    fmt::println("complex128", c_1)
}

export function example_binary_op() {
    let a = constant::make_uint64(11)
    let b = constant::make_float64(0.5)
    let c = constant::binary_op(a, token::QUO, b)
    fmt::println(c)
}

export function example_unary_op() {
    let mutable vs: [constant::Value] = [constant::make_bool(true), constant::make_float64(2.7), constant::make_uint64(42)]
    for (i, v) in vs {
        when v.kind() is {
            constant::BOOL => {
                vs[i] = constant::unary_op(token::NOT, v, 0)
            }
            constant::FLOAT => {
                vs[i] = constant::unary_op(token::SUB, v, 0)
            }
            constant::INT => {
                vs[i] = constant::unary_op(token::XOR, v, 16)
            }
        }
    }
    for v in vs {
        fmt::println(v)
    }
}

export function example_compare() {
    let vs: [constant::Value] = [
        constant::make_string("Z"), constant::make_string("bacon"), constant::make_string("go"),
        constant::make_string("Frame"), constant::make_string("defer"),
        constant::make_from_literal("\"a\"", token::STRING, 0)
    ]
    slices::sort_func(vs, function(a: constant::Value, b: constant::Value) -> integer {
        if constant::compare(a, token::LSS, b) {
            return -1
        }
        if constant::compare(a, token::GTR, b) {
            return +1
        }
        return 0
    })
    for v in vs {
        fmt::println(constant::string_val(v))
    }
}

export function example_sign() {
    let zero = constant::make_int64(0)
    let one = constant::make_int64(1)
    let neg_one = constant::make_int64(-1)
    let mk_complex = function(a: constant::Value, mutable b: constant::Value) -> constant::Value {
        b = constant::make_imag(b)
        return constant::binary_op(a, token::ADD, b)
    }
    let vs: [constant::Value] = [
        neg_one, mk_complex(zero, neg_one), mk_complex(one, neg_one), mk_complex(neg_one, one),
        mk_complex(neg_one, neg_one), zero, mk_complex(zero, zero), one, mk_complex(zero, one),
        mk_complex(one, one)
    ]
    for v in vs {
        fmt::printf("% d %s\n", constant::sign(v), v)
    }
}

export function example_val() {
    let maxint = constant::make_int64(math::MAX_INT64)
    fmt::printf("%v\n", constant::val(maxint))
    let e = constant::make_float64(math::E)
    fmt::printf("%v\n", constant::val(e))
    let mutable b = constant::make_bool(true)
    fmt::printf("%v\n", constant::val(b))
    b = constant::make(false)
    fmt::printf("%v\n", constant::val(b))
}
