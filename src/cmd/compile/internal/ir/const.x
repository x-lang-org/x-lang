// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ir/const.go
module ir

import go.constant
import math
import math.big
import cmd.compile.internal.base
import cmd.compile.internal.types
import cmd.internal.src

// new_bool returns an OLITERAL representing b as an untyped boolean.
export function new_bool(pos: src::XPos, b: boolean) -> Node {
    return new_basic_lit(pos, types::untyped_bool, constant::make_bool(b))
}

// new_int returns an OLITERAL representing v as an untyped integer.
export function new_int(pos: src::XPos, v: int64) -> Node {
    return new_basic_lit(pos, types::untyped_int, constant::make_int64(v))
}

// new_string returns an OLITERAL representing s as an untyped string.
export function new_string(pos: src::XPos, s: string) -> Node {
    return new_basic_lit(pos, types::untyped_string, constant::make_string(s))
}

// new_uintptr returns an OLITERAL representing v as a uintptr.
export function new_uintptr(pos: src::XPos, v: int64) -> Node {
    return new_basic_lit(pos, types::types[types::TUINTPTR], constant::make_int64(v))
}

// new_zero returns a zero value of the given type.
export function new_zero(pos: src::XPos, mutable typ: &types::Type) -> Node {
    when {
        typ.has_nil() => {
            return new_nil_expr(pos, typ)
        }
        typ.is_integer() => {
            return new_basic_lit(pos, typ, int_zero)
        }
        typ.is_float() => {
            return new_basic_lit(pos, typ, float_zero)
        }
        typ.is_complex() => {
            return new_basic_lit(pos, typ, complex_zero)
        }
        typ.is_boolean() => {
            return new_basic_lit(pos, typ, constant::make_bool(false))
        }
        typ.is_string() => {
            return new_basic_lit(pos, typ, constant::make_string(""))
        }
        typ.is_array() or typ.is_struct() => {
            return new_comp_lit_expr(pos, OCOMPLIT, typ, nil)
        }
    }
    base::fatalf_at(pos, "unexpected type: %v", typ)
    panic("unreachable")
}

let int_zero = constant::make_int64(0)

let float_zero = constant::to_float(int_zero)

let complex_zero = constant::to_complex(int_zero)

// new_one returns an OLITERAL representing 1 with the given type.
export function new_one(pos: src::XPos, mutable typ: &types::Type) -> Node {
    let mutable val: constant::Value = nil
    when {
        typ.is_integer() => {
            val = int_one
        }
        typ.is_float() => {
            val = float_one
        }
        typ.is_complex() => {
            val = complex_one
        }
        _ => {
            base::fatalf_at(pos, "%v cannot represent 1", typ)
        }
    }
    return new_basic_lit(pos, typ, val)
}

let int_one = constant::make_int64(1)

let float_one = constant::to_float(int_one)

let complex_one = constant::to_complex(int_one)

// Maximum size in bits for big.Ints before signaling
// overflow and also mantissa precision for big.Floats.
export const CONST_PREC = 512

export function big_float(v: constant::Value) -> &big::FloatValue {
    let mutable f = &big::FloatValue {}
    f.set_prec(CONST_PREC)
    {
        let u = constant::val(v)
        when u is {
            int64 as u => {
                f.set_int64(u)
            }
            &big::Int as u => {
                f.set_int(u)
            }
            &big::FloatValue as u => {
                f.set(u)
            }
            &big::Rat as u => {
                f.set_rat(u)
            }
            _ => {
                base::fatalf("unexpected: %v", u)
            }
        }
    }
    return f
}

// const_overflow reports whether constant value v is too large
// to represent with type t.
export function const_overflow(v: constant::Value, mutable t: &types::Type) -> boolean {
    when {
        t.is_integer() => {
            let bits = (8 * t.size()) as uint
            if t.is_unsigned() {
                let (x, ok) = constant::uint64_val(v)
                return not ok or x >> bits != 0
            }
            let (mutable x, ok) = constant::int64_val(v)
            if x < 0 {
                x = ~x
            }
            return not ok or x >> (bits - 1) != 0
        }
        t.is_float() => {
            when t.size() is {
                4 => {
                    let (f, _) = constant::float32_val(v)
                    return math::is_inf(f as float, 0)
                }
                8 => {
                    let (f, _) = constant::float64_val(v)
                    return math::is_inf(f, 0)
                }
            }
        }
        t.is_complex() => {
            let ft = types::float_for_complex(t)
            return const_overflow(constant::real(v), ft) or const_overflow(constant::imag(v), ft)
        }
    }
    base::fatalf("ConstOverflow: %v, %v", v, t)
    panic("unreachable")
}

// is_const_node reports whether n is a Go language constant (as opposed to a
// compile-time constant).
// Expressions derived from nil, like string([byte](nil)), while they
// may be known at compile time, are not Go language constants.
export function is_const_node(n: Node) -> boolean {
    return n.op() == OLITERAL
}

export function is_small_int_const(n: Node) -> boolean {
    if n.op() == OLITERAL {
        let (v, ok) = constant::int64_val(n.val())
        return ok and v as int32 as int64 == v
    }
    return false
}
