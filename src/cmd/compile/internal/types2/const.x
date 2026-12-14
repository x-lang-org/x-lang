// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file implements functions for untyped constant operands.

// Translated from go1.27.5 src/cmd/compile/internal/types2/const.go
module types2

import cmd.compile.internal.syntax
import go.constant
import go.token
import internal.types.errors as .
import math

// Checker.overflow checks that the constant x is representable by its type.
// For untyped constants, it checks that the value doesn't become
// arbitrarily large.
function (mutable check: &Checker).overflow(mutable x: &Operand, op_pos: syntax::Pos) {
    assert(x.mode() == CONSTANT_)
    if x.val.kind() == constant::UNKNOWN {
        check.error(at_pos(op_pos), INVALID_CONST_VAL, "constant result is not representable")
        return
    }
    if is_typed(x.typ()) {
        check.representable(x, assert_as<&Basic>(x.typ().underlying()))
        return
    }
    // Untyped integer values must not grow arbitrarily.
    const PREC = 512
    if x.val.kind() == constant::INT and constant::bit_len(x.val) > PREC {
        let mutable op = op_name(x.expr)
        if op != "" {
            op += " "
        }
        check.errorf(at_pos(op_pos), INVALID_CONST_VAL, "constant %soverflow", op)
        x.val = constant::make_unknown()
        return
    }
    // String values must not become arbitrarily long (go.dev/issue/78346).
    const MAX_LEN = 2e9 as int64
    if x.val.kind() == constant::STRING {
        let len = constant::string_len(x.val)
        if len > MAX_LEN {
            check.errorf(at_pos(op_pos), INVALID_CONST_VAL, "constant string too long (%d bytes > %d bytes)", len, MAX_LEN)
            x.val = constant::make_unknown()
            return
        }
    }
}

// representable_const reports whether x can be represented as
// value of the given basic type and for the configuration
// provided (only needed for int/uint sizes).
// If rounded != nil, *rounded is set to the rounded value of x for
// representable floating-point and complex values, and to an Int
// value for integer values; it is left alone otherwise.
// It is ok to provide the addressof the first argument for rounded.
// The check parameter may be nil if representableConst is invoked
// (indirectly) through an exported API call (AssignableTo, ConvertibleTo)
// because we don't need the Checker's config for those calls.
function representable_const(x: constant::Value, check: &Checker, typ: &Basic, mutable rounded: &constant::Value) -> boolean {
    if x.kind() == constant::UNKNOWN {
        return true
    }
    let mutable conf: &Config = nil
    if check != nil {
        conf = check.conf
    }
    let sizeof = function(t: Type) -> int64 {
        let s = conf.sizeof(t)
        return s
    }
    when {
        is_integer(typ) => {
            let x = constant::to_int(x)
            if x.kind() != constant::INT {
                return false
            }
            if rounded != nil {
                *rounded = x
            }
            {
                let (x, ok) = constant::int64_val(x)
                if ok {
                    when typ.kind_field is {
                        INT => {
                            let s = (sizeof(typ) as uint) * 8
                            return ((-1) as int64) << (s - 1) <= x and x <= ((1 as int64) << (s - 1)) - 1
                        }
                        INT8 => {
                            const S = 8
                            return -1 << (S - 1) <= x and x <= (1 << (S - 1)) - 1
                        }
                        INT16 => {
                            const S = 16
                            return -1 << (S - 1) <= x and x <= (1 << (S - 1)) - 1
                        }
                        INT32 => {
                            const S = 32
                            return -1 << (S - 1) <= x and x <= (1 << (S - 1)) - 1
                        }
                        INT64 | UNTYPED_INT => {
                            return true
                        }
                        UINT | UINTPTR => {
                            {
                                let s = (sizeof(typ) as uint) * 8
                                if s < 64 {
                                    return 0 <= x and x <= ((1 as int64) << s) - 1
                                }
                            }
                            return 0 <= x
                        }
                        UINT8 => {
                            const S = 8
                            return 0 <= x and x <= (1 << S) - 1
                        }
                        UINT16 => {
                            const S = 16
                            return 0 <= x and x <= (1 << S) - 1
                        }
                        UINT32 => {
                            const S = 32
                            return 0 <= x and x <= (1 << S) - 1
                        }
                        UINT64 => {
                            return 0 <= x
                        }
                        _ => {
                            panic("unreachable")
                        }
                    }
                }
            }
            {
                let n = constant::bit_len(x)
                when typ.kind_field is {
                    UINT | UINTPTR => {
                        let s = (sizeof(typ) as uint) * 8
                        return constant::sign(x) >= 0 and n <= s as integer
                    }
                    UINT64 => {
                        return constant::sign(x) >= 0 and n <= 64
                    }
                    UNTYPED_INT => {
                        return true
                    }
                }
            }
        }
        is_float(typ) => {
            let x = constant::to_float(x)
            if x.kind() != constant::FLOAT {
                return false
            }
            when typ.kind_field is {
                FLOAT32 => {
                    if rounded == nil {
                        return fits_float32(x)
                    }
                    let r = round_float32(x)
                    if r != nil {
                        *rounded = r
                        return true
                    }
                }
                FLOAT64 => {
                    if rounded == nil {
                        return fits_float64(x)
                    }
                    let r = round_float64(x)
                    if r != nil {
                        *rounded = r
                        return true
                    }
                }
                UNTYPED_FLOAT => {
                    return true
                }
                _ => {
                    panic("unreachable")
                }
            }
        }
        is_complex(typ) => {
            let x = constant::to_complex(x)
            if x.kind() != constant::COMPLEX {
                return false
            }
            when typ.kind_field is {
                COMPLEX64 => {
                    if rounded == nil {
                        return fits_float32(constant::real(x)) and fits_float32(constant::imag(x))
                    }
                    let re = round_float32(constant::real(x))
                    let im = round_float32(constant::imag(x))
                    if re != nil and im != nil {
                        *rounded = constant::binary_op(re, token::ADD, constant::make_imag(im))
                        return true
                    }
                }
                COMPLEX128 => {
                    if rounded == nil {
                        return fits_float64(constant::real(x)) and fits_float64(constant::imag(x))
                    }
                    let re = round_float64(constant::real(x))
                    let im = round_float64(constant::imag(x))
                    if re != nil and im != nil {
                        *rounded = constant::binary_op(re, token::ADD, constant::make_imag(im))
                        return true
                    }
                }
                UNTYPED_COMPLEX => {
                    return true
                }
                _ => {
                    panic("unreachable")
                }
            }
        }
        is_string(typ) => {
            return x.kind() == constant::STRING
        }
        is_boolean(typ) => {
            return x.kind() == constant::BOOL
        }
    }
    return false
}

function fits_float32(x: constant::Value) -> boolean {
    let (f32, _) = constant::float32_val(x)
    let f = f32 as float
    return not math::is_inf(f, 0)
}

function round_float32(x: constant::Value) -> constant::Value {
    let (f32, _) = constant::float32_val(x)
    let f = f32 as float
    if not math::is_inf(f, 0) {
        return constant::make_float64(f)
    }
    return nil
}

function fits_float64(x: constant::Value) -> boolean {
    let (f, _) = constant::float64_val(x)
    return not math::is_inf(f, 0)
}

function round_float64(x: constant::Value) -> constant::Value {
    let (f, _) = constant::float64_val(x)
    if not math::is_inf(f, 0) {
        return constant::make_float64(f)
    }
    return nil
}

// Checker.representable checks that a constant operand is representable in the given
// basic type.
function (mutable check: &Checker).representable(mutable x: &Operand, typ: &Basic) {
    let (v, code) = check.representation(x, typ)
    if code != 0 {
        check.invalid_conversion(code, x, typ)
        x.invalidate()
        return
    }
    assert(v != nil)
    x.val = v
}

// Checker.representation returns the representation of the constant operand x as the
// basic type typ.
// If no such representation is possible, it returns a non-zero error code.
function (check: &Checker).representation(mutable x: &Operand, typ: &Basic) -> (constant::Value, Code) {
    assert(x.mode() == CONSTANT_)
    let mutable v = x.val
    if not representable_const(x.val, check, typ, &v) {
        if is_numeric(x.typ()) and is_numeric(typ) {
            if not is_integer(x.typ()) and is_integer(typ) {
                return (nil, TRUNCATED_FLOAT)
            } else {
                return (nil, NUMERIC_OVERFLOW)
            }
        }
        return (nil, INVALID_CONST_VAL)
    }
    return (v, 0)
}

function (mutable check: &Checker).invalid_conversion(code: Code, x: &Operand, target: Type) {
    let mutable msg = "cannot convert %s to type %s"
    when code is {
        TRUNCATED_FLOAT => {
            msg = "%s truncated to %s"
        }
        NUMERIC_OVERFLOW => {
            msg = "%s overflows %s"
        }
    }
    check.errorf(x, code, msg, x, target)
}

// Checker.convert_untyped attempts to set the type of an untyped value to the target type.
function (mutable check: &Checker).convert_untyped(mutable x: &Operand, target: Type) {
    let (new_type, val, code) = check.implicit_type_and_value(x, target)
    if code != 0 {
        let mutable t = target
        if not is_type_param(target) {
            t = safe_underlying(target)
        }
        check.invalid_conversion(code, x, t)
        x.invalidate()
        return
    }
    if val != nil {
        x.val = val
        check.update_expr_val(x.expr, val)
    }
    if new_type != x.typ() {
        x.typ_ = new_type
        check.update_expr_type(x.expr, new_type, false)
    }
}
