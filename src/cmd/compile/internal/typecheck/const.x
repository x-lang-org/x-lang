// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/typecheck/const.go
module typecheck

import fmt
import go.constant
import go.token
import math
import math.big
import unicode
import cmd.compile.internal.base
import cmd.compile.internal.ir
import cmd.compile.internal.types

function round_float(v: constant::Value, sz: int64) -> constant::Value {
    when sz is {
        4 => {
            let (f, _) = constant::float32_val(v)
            return make_float64(f as float)
        }
        8 => {
            let (f, _) = constant::float64_val(v)
            return make_float64(f)
        }
    }
    base::fatalf("unexpected size: %v", sz)
    panic("unreachable")
}

// truncate float literal fv to 32-bit or 64-bit precision
// according to type; return truncated value.
function truncfltlit(v: constant::Value, mutable t: &types::Type) -> constant::Value {
    if t.is_untyped() {
        return v
    }
    return round_float(v, t.size())
}

// truncate Real and Imag parts of Mpcplx to 32-bit or 64-bit
// precision, according to type; return truncated value. In case of
// overflow, calls Errorf but does not truncate the input value.
function trunccmplxlit(v: constant::Value, mutable t: &types::Type) -> constant::Value {
    if t.is_untyped() {
        return v
    }
    let fsz = t.size() / 2
    return make_complex(round_float(constant::real(v), fsz), round_float(constant::imag(v), fsz))
}

// TODO(mdempsky): Replace these with better APIs.
function convlit(n: ir::Node, t: &types::Type) -> ir::Node {
    return convlit1(n, t, false, nil)
}

export function default_lit(n: ir::Node, t: &types::Type) -> ir::Node {
    return convlit1(n, t, false, nil)
}

// convlit1 converts an untyped expression n to type t. If n already
// has a type, convlit1 has no effect.
// For explicit conversions, t must be non-nil, and integer-to-string
// conversions are allowed.
// For implicit conversions (e.g., assignments), t may be nil; if so,
// n is converted to its default type.
// If there's an error converting n to t, context is used in the error
// message.
function convlit1(mutable n: ir::Node, mutable t: &types::Type, explicit: boolean, context: () -> string) -> ir::Node {
    if explicit and t == nil {
        base::fatalf("explicit conversion missing type")
    }
    if t != nil and t.is_untyped() {
        base::fatalf("bad conversion to untyped: %v", t)
    }
    if n == nil or n.type() == nil {
        return n
    }
    if not n.type().is_untyped() {
        return n
    }
    if n.type().kind() == types::TNIL {
        if n.op() != ir::ONIL {
            base::fatalf("unexpected op: %v (%v)", n, n.op())
        }
        n = ir::copy(n)
        if t == nil {
            base::fatalf("use of untyped nil")
        }
        if not t.has_nil() {
            return n
        }
        n.set_type(t)
        return n
    }
    if t == nil or not ir::ok_for_const[t.kind()] {
        t = default_type(n.type())
    }
    when n.op() is {
        ir::OLITERAL => {
            let v = convert_val(n.val(), t, explicit)
            if v.kind() == constant::UNKNOWN {
                n = ir::new_const_expr(n.val(), n)
                break
            }
            n = ir::new_const_expr(v, n)
            n.set_type(t)
            return n
        }
        ir::OPLUS | ir::ONEG | ir::OBITNOT | ir::ONOT | ir::OREAL | ir::OIMAG => {
            let ot = operand_type(n.op(), t)
            if ot == nil {
                n = default_lit(n, nil)
                break
            }
            let mutable n = assert_as<&ir::UnaryExpr>(n)
            n.x = convlit(n.x, ot)
            if n.x.type() == nil {
                n.mini_expr.set_type(nil)
                return n
            }
            n.mini_expr.set_type(t)
            return n
        }
        ir::OADD | ir::OSUB | ir::OMUL | ir::ODIV | ir::OMOD | ir::OOR | ir::OXOR | ir::OAND | ir::OANDNOT | ir::OOROR | ir::OANDAND | ir::OCOMPLEX => {
            let ot = operand_type(n.op(), t)
            if ot == nil {
                n = default_lit(n, nil)
                break
            }
            let mutable l: ir::Node = nil
            let mutable r: ir::Node = nil
            when n is {
                &ir::BinaryExpr as n => {
                    n.x = convlit(n.x, ot)
                    n.y = convlit(n.y, ot)
                    (l, r) = (n.x, n.y)
                }
                &ir::LogicalExpr as n => {
                    n.x = convlit(n.x, ot)
                    n.y = convlit(n.y, ot)
                    (l, r) = (n.x, n.y)
                }
            }
            if l.type() == nil or r.type() == nil {
                n.set_type(nil)
                return n
            }
            if not types::identical(l.type(), r.type()) {
                base::errorf("invalid operation: %v (mismatched types %v and %v)", n, l.type(), r.type())
                n.set_type(nil)
                return n
            }
            n.set_type(t)
            return n
        }
        ir::OEQ | ir::ONE | ir::OLT | ir::OLE | ir::OGT | ir::OGE => {
            let mutable n = assert_as<&ir::BinaryExpr>(n)
            if not t.is_boolean() {
                break
            }
            n.mini_expr.set_type(t)
            return n
        }
        ir::OLSH | ir::ORSH => {
            let mutable n = assert_as<&ir::BinaryExpr>(n)
            n.x = convlit1(n.x, t, explicit, nil)
            n.mini_expr.set_type(n.x.type())
            if n.mini_expr.type() != nil and not n.mini_expr.type().is_integer() {
                base::errorf("invalid operation: %v (shift of type %v)", n, n.mini_expr.type())
                n.mini_expr.set_type(nil)
            }
            return n
        }
        _ => {
            base::fatalf("unexpected untyped expression: %v", n)
        }
    }
    if explicit {
        base::fatalf("cannot convert %L to type %v", n, t)
    } else if context != nil {
        base::fatalf("cannot use %L as type %v in %s", n, t, context())
    } else {
        base::fatalf("cannot use %L as type %v", n, t)
    }
    n.set_type(nil)
    return n
}

function operand_type(op: ir::Op, mutable t: &types::Type) -> &types::Type {
    when op is {
        ir::OCOMPLEX => {
            if t.is_complex() {
                return types::float_for_complex(t)
            }
        }
        ir::OREAL | ir::OIMAG => {
            if t.is_float() {
                return types::complex_for_float(t)
            }
        }
        _ => {
            if okfor[op][t.kind()] {
                return t
            }
        }
    }
    return nil
}

// convert_val converts v into a representation appropriate for t. If
// no such representation exists, it returns constant.MakeUnknown()
// instead.
// If explicit is true, then conversions from integer to string are
// also allowed.
export function convert_val(mutable v: constant::Value, mutable t: &types::Type, explicit: boolean) -> constant::Value {
    {
        let ct = v.kind()
        when ct is {
            constant::BOOL => {
                if t.is_boolean() {
                    return v
                }
            }
            constant::STRING => {
                if t.is_string() {
                    return v
                }
            }
            constant::INT => {
                if explicit and t.is_string() {
                    return tostr(v)
                }
                {
                    when {
                        t.is_integer() => {
                            v = toint(v)
                            return v
                        }
                        t.is_float() => {
                            v = toflt(v)
                            v = truncfltlit(v, t)
                            return v
                        }
                        t.is_complex() => {
                            v = tocplx(v)
                            v = trunccmplxlit(v, t)
                            return v
                        }
                    }
                }
            }
            constant::FLOAT | constant::COMPLEX => {
                when {
                    t.is_integer() => {
                        v = toint(v)
                        return v
                    }
                    t.is_float() => {
                        v = toflt(v)
                        v = truncfltlit(v, t)
                        return v
                    }
                    t.is_complex() => {
                        v = tocplx(v)
                        v = trunccmplxlit(v, t)
                        return v
                    }
                }
            }
        }
    }
    return constant::make_unknown()
}

function tocplx(v: constant::Value) -> constant::Value {
    return constant::to_complex(v)
}

function toflt(mutable v: constant::Value) -> constant::Value {
    if v.kind() == constant::COMPLEX {
        v = constant::real(v)
    }
    return constant::to_float(v)
}

function toint(mutable v: constant::Value) -> constant::Value {
    if v.kind() == constant::COMPLEX {
        v = constant::real(v)
    }
    {
        let v = constant::to_int(v)
        if v.kind() == constant::INT {
            return v
        }
    }
    let mutable f = ir::big_float(v)
    if f.mant_exp(nil) > 2 * ir::CONST_PREC {
        base::errorf("integer too large")
    } else {
        let mutable t = big::FloatValue {}
        t.parse(fmt::sprint(v), 0)
        if t.is_int() {
            base::errorf("constant truncated to integer")
        } else {
            base::errorf("constant %v truncated to integer", v)
        }
    }
    return constant::make_unknown()
}

function tostr(mutable v: constant::Value) -> constant::Value {
    if v.kind() == constant::INT {
        let mutable r = unicode::REPLACEMENT_CHAR
        {
            let (x, ok) = constant::uint64_val(v)
            if ok and x <= unicode::MAX_RUNE {
                r = x as character
            }
        }
        v = constant::make_string(r as string)
    }
    return v
}

function make_float64(f: float) -> constant::Value {
    if math::is_inf(f, 0) {
        base::fatalf("infinity is not a valid constant")
    }
    return constant::make_float64(f)
}

function make_complex(real: constant::Value, imag: constant::Value) -> constant::Value {
    return constant::binary_op(constant::to_float(real), token::ADD, constant::make_imag(constant::to_float(imag)))
}

// DefaultLit on both nodes simultaneously;
// if they're both ideal going in they better
// get the same type going out.
// force means must assign concrete (non-ideal) type.
// The results of defaultlit2 MUST be assigned back to l and r, e.g.
// n.Left, n.Right = defaultlit2(n.Left, n.Right, force)
function defaultlit2(mutable l: ir::Node, mutable r: ir::Node, force: boolean) -> (ir::Node, ir::Node) {
    if l.type() == nil or r.type() == nil {
        return (l, r)
    }
    if not l.type().is_interface() and not r.type().is_interface() {
        if l.type().is_boolean() != r.type().is_boolean() {
            return (l, r)
        }
        if l.type().is_string() != r.type().is_string() {
            return (l, r)
        }
    }
    if not l.type().is_untyped() {
        r = convlit(r, l.type())
        return (l, r)
    }
    if not r.type().is_untyped() {
        l = convlit(l, r.type())
        return (l, r)
    }
    if not force {
        return (l, r)
    }
    if ir::is_nil(l) or ir::is_nil(r) {
        return (l, r)
    }
    let t = default_type(mix_untyped(l.type(), r.type()))
    l = convlit(l, t)
    r = convlit(r, t)
    return (l, r)
}

function mix_untyped(t1: &types::Type, t2: &types::Type) -> &types::Type {
    if t1 == t2 {
        return t1
    }
    let rank = function(t: &types::Type) -> integer {
        when t is {
            types::untyped_int => {
                return 0
            }
            types::untyped_rune => {
                return 1
            }
            types::untyped_float => {
                return 2
            }
            types::untyped_complex => {
                return 3
            }
        }
        base::fatalf("bad type %v", t)
        panic("unreachable")
    }
    if rank(t2) > rank(t1) {
        return t2
    }
    return t1
}

function default_type(mutable t: &types::Type) -> &types::Type {
    if not t.is_untyped() or t.kind() == types::TNIL {
        return t
    }
    when t is {
        types::untyped_bool => {
            return types::types[types::TBOOL]
        }
        types::untyped_string => {
            return types::types[types::TSTRING]
        }
        types::untyped_int => {
            return types::types[types::TINT]
        }
        types::untyped_rune => {
            return types::rune_type
        }
        types::untyped_float => {
            return types::types[types::TFLOAT64]
        }
        types::untyped_complex => {
            return types::types[types::TCOMPLEX128]
        }
    }
    base::fatalf("bad type %v", t)
    return nil
}

// index_const returns the index value of constant Node n.
export function index_const(n: ir::Node) -> int64 {
    return ir::int_val(types::types[types::TINT], toint(n.val()))
}

// call_or_chan reports whether n is a call or channel operation.
function call_or_chan(n: ir::Node) -> boolean {
    when n.op() is {
        ir::OAPPEND | ir::OCALL | ir::OCALLFUNC | ir::OCALLINTER | ir::OCALLMETH | ir::OCAP | ir::OCLEAR | ir::OCLOSE | ir::OCOMPLEX | ir::OCOPY | ir::ODELETE | ir::OIMAG | ir::OLEN | ir::OMAKE | ir::OMAX | ir::OMIN | ir::ONEW | ir::OPANIC | ir::OPRINT | ir::OPRINTLN | ir::OREAL | ir::ORECOVER | ir::ORECV | ir::OUNSAFEADD | ir::OUNSAFESLICE | ir::OUNSAFESLICEDATA | ir::OUNSAFESTRING | ir::OUNSAFESTRINGDATA => {
            return true
        }
    }
    return false
}
