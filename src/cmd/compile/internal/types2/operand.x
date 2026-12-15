// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file defines operands and associated operations.

// X 0.0.1 — src/cmd/compile/internal/types2/operand.x
module types2

import bytes
import cmd.compile.internal.syntax
import fmt
import go.constant
import internal.types.errors as .

// An operandMode specifies the (addressing) mode of an operand.
type OperandMode = byte

const INVALID_inner: OperandMode = 0

const NOVALUE: OperandMode = 1

const BUILTIN: OperandMode = 2

const TYPEXPR: OperandMode = 3

const CONSTANT_: OperandMode = 4

const VARIABLE: OperandMode = 5

const MAPINDEX: OperandMode = 6

const VALUE: OperandMode = 7

const NILVALUE: OperandMode = 8

const COMMAOK: OperandMode = 9

const COMMAERR: OperandMode = 10

const CGOFUNC: OperandMode = 11

let operand_mode_string = ([string; 12]) { "invalid operand", "no value", "built-in", "type", "constant", "variable", "map index expression", "value", "nil", "comma, ok expression", "comma, error expression", "cgo function" }

// An operand represents an intermediate value during type checking.
// Operands have an (addressing) mode, the expression evaluating to
// the operand, the operand's type, a value for constants, and an id
// for built-in functions.
// The zero value of operand is a ready to use invalid operand.
struct Operand {
    mode_: OperandMode,
    expr: syntax::Expr,
    typ_: Type,
    val: constant::Value,
    id: BuiltinId,
}

function (x: &Operand).mode() -> OperandMode {
    return x.mode_
}

function (x: &Operand).typ() -> Type {
    return x.typ_
}

function (mutable x: &Operand).is_valid() -> boolean {
    return x.mode() != INVALID_inner
}

function (mutable x: &Operand).invalidate() {
    x.mode_ = INVALID_inner
}

// Operand.pos returns the position of the expression corresponding to x.
// If x is invalid the position is nopos.
export function (x: &Operand).pos() -> syntax::Pos {
    if x.expr == nil {
        return nopos
    }
    return x.expr.pos()
}

// Operand string formats
// (not all "untyped" cases can appear due to the type system,
// but they fall out naturally here)
// mode       format
// invalid    <expr> (               <mode>                    )
// novalue    <expr> (               <mode>                    )
// builtin    <expr> (               <mode>                    )
// typexpr    <expr> (               <mode>                    )
// constant   <expr> (<untyped kind> <mode>                    )
// constant   <expr> (               <mode>       of type <typ>)
// constant   <expr> (<untyped kind> <mode> <val>              )
// constant   <expr> (               <mode> <val> of type <typ>)
// variable   <expr> (<untyped kind> <mode>                    )
// variable   <expr> (               <mode>       of type <typ>)
// mapindex   <expr> (<untyped kind> <mode>                    )
// mapindex   <expr> (               <mode>       of type <typ>)
// value      <expr> (<untyped kind> <mode>                    )
// value      <expr> (               <mode>       of type <typ>)
// nilvalue   untyped nil
// nilvalue   nil    (                            of type <typ>)
// commaok    <expr> (<untyped kind> <mode>                    )
// commaok    <expr> (               <mode>       of type <typ>)
// commaerr   <expr> (<untyped kind> <mode>                    )
// commaerr   <expr> (               <mode>       of type <typ>)
// cgofunc    <expr> (<untyped kind> <mode>                    )
// cgofunc    <expr> (               <mode>       of type <typ>)
function operand_string(mutable x: &Operand, qf: Qualifier) -> string {
    if IS_TYPES2 {
        if x.mode() == NILVALUE {
            when x.typ() is {
                nil | typ[INVALID] => {
                    return "nil (with invalid type)"
                }
                typ[UNTYPED_NIL] => {
                    return "nil"
                }
                _ => {
                    return fmt::sprintf("nil (of type %s)", type_string(x.typ(), qf))
                }
            }
        }
    } else {
        if x.mode() == VALUE and x.typ() == typ[UNTYPED_NIL] {
            return "nil"
        }
    }
    let mutable buf = bytes::Buffer {}
    let mutable expr: string = ""
    if x.expr != nil {
        expr = expr_string(x.expr)
    } else {
        when x.mode() is {
            BUILTIN => {
                expr = predeclared_funcs[x.id].name
            }
            TYPEXPR => {
                expr = type_string(x.typ(), qf)
            }
            CONSTANT_ => {
                expr = x.val.string()
            }
        }
    }
    if expr != "" {
        buf.write_string(expr)
        buf.write_string(" (")
    }
    let mutable has_type = false
    when x.mode() is {
        INVALID_inner | NOVALUE | BUILTIN | TYPEXPR => {
        }
        _ => {
            if x.typ() != nil {
                if is_untyped(x.typ()) {
                    buf.write_string((assert_as<&Basic>(x.typ())).name_field)
                    buf.write_byte(' ')
                    break
                }
                has_type = true
            }
        }
    }
    buf.write_string(operand_mode_string[x.mode()])
    if x.mode() == CONSTANT_ {
        {
            let s = x.val.string()
            if s != expr {
                buf.write_byte(' ')
                buf.write_string(s)
            }
        }
    }
    if has_type {
        if is_valid(x.typ()) {
            let mutable desc: string = ""
            if is_generic(x.typ()) {
                desc = "generic "
            }
            let (tpar, _) = try_as<&TypeParam>(unalias(x.typ()))
            if tpar == nil {
                when x.typ() is {
                    &Alias | &Named => {
                        let mutable what = composite_kind(x.typ())
                        if what == "" {
                            what = (assert_as<&Basic>(x.typ().underlying())).name_field
                        }
                        desc += what + " "
                    }
                }
            }
            buf.write_string(" of " + desc + "type ")
            write_type(&buf, x.typ(), qf)
            if tpar != nil {
                buf.write_string(" constrained by ")
                write_type(&buf, tpar.bound, qf)
                if has_empty_typeset(tpar) {
                    buf.write_string(" with empty type set")
                }
            }
        } else {
            buf.write_string(" with invalid type")
        }
    }
    if expr != "" {
        buf.write_byte(')')
    }
    return buf.string()
}

// composite_kind returns the kind of the given composite type
// ("array", "slice", etc.) or the empty string if typ is not
// composite but a basic type.
function composite_kind(typ: Type) -> string {
    when typ.underlying() is {
        &Basic => {
            return ""
        }
        &Array => {
            return "array"
        }
        &Slice => {
            return "slice"
        }
        &Struct => {
            return "struct"
        }
        &Pointer => {
            return "pointer"
        }
        &Signature => {
            return "func"
        }
        &Interface => {
            return "interface"
        }
        &Map => {
            return "map"
        }
        &Chan => {
            return "chan"
        }
        &Tuple => {
            return "tuple"
        }
        &Union => {
            return "union"
        }
        _ => {
            panic("unreachable")
        }
    }
}

export function (x: &Operand).string() -> string {
    return operand_string(x, nil)
}

// Operand.set_const sets x to the untyped constant for literal lit.
function (mutable x: &Operand).set_const(k: syntax::LitKind, lit: string) {
    let mutable kind: BasicKind = 0
    when k is {
        syntax::INT_LIT => {
            kind = UNTYPED_INT
        }
        syntax::FLOAT_LIT => {
            kind = UNTYPED_FLOAT
        }
        syntax::IMAG_LIT => {
            kind = UNTYPED_COMPLEX
        }
        syntax::RUNE_LIT => {
            kind = UNTYPED_RUNE
        }
        syntax::STRING_LIT => {
            kind = UNTYPED_STRING
        }
        _ => {
            panic("unreachable")
        }
    }
    let val = make_from_literal(lit, k)
    if val.kind() == constant::UNKNOWN {
        x.invalidate()
        x.typ_ = typ[INVALID]
        return
    }
    x.mode_ = CONSTANT_
    x.typ_ = typ[kind]
    x.val = val
}

// Operand.is_nil reports whether x is the (untyped) nil value.
function (mutable x: &Operand).is_nil() -> boolean {
    if IS_TYPES2 {
        return x.mode() == NILVALUE
    } else {
        return x.mode() == VALUE and x.typ() == typ[UNTYPED_NIL]
    }
}

// Operand.assignable_to reports whether x is assignable to a variable of type T. If the
// result is false and a non-nil cause is provided, it may be set to a more
// detailed explanation of the failure (result != ""). The returned error code
// is only valid if the (first) result is false. The check parameter may be nil
// if assignableTo is invoked through an exported API call, i.e., when all
// methods have been type-checked.
function (mutable x: &Operand).assignable_to(mutable check: &Checker, mutable t_1: Type, mutable cause: &string) -> (boolean, Code) {
    if not x.is_valid() or not is_valid(t_1) {
        return (true, 0)
    }
    let orig_t = t_1
    let v = unalias(x.typ())
    t_1 = unalias(t_1)
    if identical(v, t_1) {
        return (true, 0)
    }
    let vu = v.underlying()
    let tu = t_1.underlying()
    let (mutable vp, _) = try_as<&TypeParam>(v)
    let (mutable tp, _) = try_as<&TypeParam>(t_1)
    if is_untyped(vu) {
        assert(vp == nil)
        if tp != nil {
            return (tp.is(function(t: &Term_inner) -> boolean {
                if t == nil {
                    return false
                }
                let (new_type, _, _) = check.implicit_type_and_value(x, t.typ)
                return new_type != nil
            }), INCOMPATIBLE_ASSIGN)
        }
        let (new_type, _, _) = check.implicit_type_and_value(x, t_1)
        return (new_type != nil, INCOMPATIBLE_ASSIGN)
    }
    if identical(vu, tu) and (not has_name(v) or not has_name(t_1)) and vp == nil and tp == nil {
        return (true, 0)
    }
    {
        let (_, ok) = try_as<&Interface>(tu)
        if (ok and tp == nil) or is_interface_ptr(tu) {
            if check.implements(v, t_1, false, cause) {
                return (true, 0)
            }
            if vp == nil {
                return (false, INVALID_IFACE_ASSIGN)
            }
            if cause != nil {
                *cause = ""
            }
        }
    }
    {
        let (vi, _) = try_as<&Interface>(vu)
        if vi != nil and vp == nil {
            if check.implements(t_1, v, false, nil) {
                if cause != nil {
                    *cause = "need type assertion"
                }
                return (false, INCOMPATIBLE_ASSIGN)
            }
        }
    }
    {
        let (vc, ok) = try_as<&Chan>(vu)
        if ok and vc.dir_field == SEND_RECV {
            {
                let (tc, ok) = try_as<&Chan>(tu)
                if ok and identical(vc.elem_field, tc.elem_field) {
                    return (not has_name(v) or not has_name(t_1), INVALID_CHAN_ASSIGN)
                }
            }
        }
    }
    if vp == nil and tp == nil {
        return (false, INCOMPATIBLE_ASSIGN)
    }
    let errorf = function(format: string, args: [any]...) {
        if check != nil and cause != nil {
            let mutable msg = check.sprintf(format, args...)
            if *cause != "" {
                msg += "\n\t" + *cause
            }
            *cause = msg
        }
    }
    if not has_name(v) and tp != nil {
        let mutable ok = false
        let mutable code = INCOMPATIBLE_ASSIGN
        tp.is(function(t_1: &Term_inner) -> boolean {
            if t_1 == nil {
                return false
            }
            (ok, code) = x.assignable_to(check, t_1.typ, cause)
            if not ok {
                errorf("cannot assign %s to %s (in %s)", x.typ(), t_1.typ, tp)
                return false
            }
            return true
        })
        return (ok, code)
    }
    if vp != nil and not has_name(t_1) {
        let mutable x = *x
        let mutable ok = false
        let mutable code = INCOMPATIBLE_ASSIGN
        vp.is(function(v: &Term_inner) -> boolean {
            if v == nil {
                return false
            }
            x.typ_ = v.typ
            (ok, code) = x.assignable_to(check, t_1, cause)
            if not ok {
                errorf("cannot assign %s (in %s) to %s", v.typ, vp, orig_t)
                return false
            }
            return true
        })
        return (ok, code)
    }
    return (false, INCOMPATIBLE_ASSIGN)
}
