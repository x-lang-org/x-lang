// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file implements typechecking of conversions.

// Translated from go1.27.5 src/cmd/compile/internal/types2/conversions.go
module types2

import go.constant
import internal.types.errors as .
import unicode

// Checker.conversion type-checks the conversion T(x).
// The result is in x.
function (mutable check: &Checker).conversion(mutable x: &Operand, t_1: Type) {
    let const_arg = x.mode() == CONSTANT_
    let const_convertible_to = function(t: Type, mutable val: &constant::Value) -> boolean {
        {
            let (t, _) = try_as<&Basic>(t.underlying())
            when {
                t == nil => {
                }
                representable_const(x.val, check, t, val) => {
                    return true
                }
                is_integer(x.typ()) and is_string(t) => {
                    let mutable codepoint = unicode::REPLACEMENT_CHAR
                    {
                        let (i, ok) = constant::uint64_val(x.val)
                        if ok and i <= unicode::MAX_RUNE {
                            codepoint = i as character
                        }
                    }
                    if val != nil {
                        *val = constant::make_string(codepoint as string)
                    }
                    return true
                }
            }
        }
        return false
    }
    let mutable ok: boolean = false
    let mutable cause: string = ""
    when {
        const_arg and is_const_type(t_1) => {
            ok = const_convertible_to(t_1, &x.val)
            if not ok and is_integer(x.typ()) and is_integer(t_1) {
                check.errorf(x, INVALID_CONVERSION, "constant %s overflows %s", x.val, t_1)
                x.invalidate()
                return
            }
        }
        const_arg and is_type_param(t_1) => {
            ok = under_is(t_1, function(u: Type) -> boolean {
                if u == nil {
                    cause = check.sprintf("%s does not contain specific types", t_1)
                    return false
                }
                if is_string(x.typ()) and is_bytes_or_runes(u) {
                    return true
                }
                if not const_convertible_to(u, nil) {
                    if is_integer(x.typ()) and is_integer(u) {
                        cause = check.sprintf("constant %s overflows %s (in %s)", x.val, u, t_1)
                    } else {
                        cause = check.sprintf("cannot convert %s to type %s (in %s)", x, u, t_1)
                    }
                    return false
                }
                return true
            })
            x.mode_ = VALUE
        }
        x.convertible_to(check, t_1, &cause) => {
            ok = true
            x.mode_ = VALUE
        }
    }
    if not ok {
        if cause != "" {
            check.errorf(x, INVALID_CONVERSION, "cannot convert %s to type %s: %s", x, t_1, cause)
        } else {
            check.errorf(x, INVALID_CONVERSION, "cannot convert %s to type %s", x, t_1)
        }
        x.invalidate()
        return
    }
    if is_untyped(x.typ()) {
        let mutable final = t_1
        if IS_TYPES2 and x.typ() == typ[UNTYPED_NIL] {
        } else if is_non_type_param_interface(t_1) or (const_arg and not is_const_type(t_1)) or (not IS_TYPES2 and x.is_nil()) {
            final = default(x.typ())
        } else if x.mode() == CONSTANT_ and is_integer(x.typ()) and all_string(t_1) {
            final = x.typ()
        }
        check.update_expr_type(x.expr, final, true)
    }
    x.typ_ = t_1
}

// Operand.convertible_to reports whether T(x) is valid. In the failure case, *cause
// may be set to the cause for the failure.
// The check parameter may be nil if convertibleTo is invoked through an
// exported API call, i.e., when all methods have been type-checked.
function (mutable x: &Operand).convertible_to(mutable check: &Checker, mutable t: Type, mutable cause: &string) -> boolean {
    {
        let (ok, _) = x.assignable_to(check, t, cause)
        if ok {
            return true
        }
    }
    let orig_t = t
    let v = unalias(x.typ())
    t = unalias(t)
    let vu = v.underlying()
    let tu = t.underlying()
    let (mutable vp, _) = try_as<&TypeParam>(v)
    let (mutable tp, _) = try_as<&TypeParam>(t)
    if identical_ignore_tags(vu, tu) and vp == nil and tp == nil {
        return true
    }
    {
        let (v, ok) = try_as<&Pointer>(v)
        if ok {
            {
                let (t, ok) = try_as<&Pointer>(t)
                if ok {
                    if identical_ignore_tags(v.base.underlying(), t.base.underlying()) and not is_type_param(v.base) and not is_type_param(t.base) {
                        return true
                    }
                }
            }
        }
    }
    if is_integer_or_float(vu) and is_integer_or_float(tu) {
        return true
    }
    if is_complex(vu) and is_complex(tu) {
        return true
    }
    if (is_integer(vu) or is_bytes_or_runes(vu)) and is_string(tu) {
        return true
    }
    if is_string(vu) and is_bytes_or_runes(tu) {
        return true
    }
    if (is_pointer(vu) or is_uintptr(vu)) and is_unsafe_pointer(tu) {
        return true
    }
    if is_unsafe_pointer(vu) and (is_pointer(tu) or is_uintptr(tu)) {
        return true
    }
    {
        let (mutable s, _) = try_as<&Slice>(vu)
        if s != nil {
            when tu is {
                &Array as a => {
                    if identical(s.elem(), a.elem()) {
                        if check == nil or check.allow_version(go1_20) {
                            return true
                        }
                        if cause != nil {
                            *cause = "conversion of slice to array requires go1.20 or later"
                        }
                        return false
                    }
                }
                &Pointer as a => {
                    {
                        let (mutable a, _) = try_as<&Array>(a.elem().underlying())
                        if a != nil {
                            if identical(s.elem(), a.elem()) {
                                if check == nil or check.allow_version(go1_17) {
                                    return true
                                }
                                if cause != nil {
                                    *cause = "conversion of slice to array pointer requires go1.17 or later"
                                }
                                return false
                            }
                        }
                    }
                }
            }
        }
    }
    if vp == nil and tp == nil {
        return false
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
    when {
        vp != nil and tp != nil => {
            let mutable x = *x
            return vp.is(function(v: &Term_inner) -> boolean {
                if v == nil {
                    return false
                }
                x.typ_ = v.typ
                return tp.is(function(t: &Term_inner) -> boolean {
                    if t == nil {
                        return false
                    }
                    if not x.convertible_to(check, t.typ, cause) {
                        errorf("cannot convert %s (in %s) to type %s (in %s)", v.typ, vp, t.typ, tp)
                        return false
                    }
                    return true
                })
            })
        }
        vp != nil => {
            let mutable x = *x
            return vp.is(function(v: &Term_inner) -> boolean {
                if v == nil {
                    return false
                }
                x.typ_ = v.typ
                if not x.convertible_to(check, t, cause) {
                    errorf("cannot convert %s (in %s) to type %s", v.typ, vp, orig_t)
                    return false
                }
                return true
            })
        }
        tp != nil => {
            return tp.is(function(t: &Term_inner) -> boolean {
                if t == nil {
                    return false
                }
                if not x.convertible_to(check, t.typ, cause) {
                    errorf("cannot convert %s to type %s (in %s)", x.typ(), t.typ, tp)
                    return false
                }
                return true
            })
        }
    }
    return false
}

function is_uintptr(typ: Type) -> boolean {
    let (t, _) = try_as<&Basic>(typ.underlying())
    return t != nil and t.kind_field == UINTPTR
}

function is_unsafe_pointer(typ: Type) -> boolean {
    let (t, _) = try_as<&Basic>(typ.underlying())
    return t != nil and t.kind_field == UNSAFE_POINTER
}

function is_pointer(typ: Type) -> boolean {
    let (_, ok) = try_as<&Pointer>(typ.underlying())
    return ok
}

function is_bytes_or_runes(typ: Type) -> boolean {
    {
        let (s, _) = try_as<&Slice>(typ.underlying())
        if s != nil {
            let (t, _) = try_as<&Basic>(s.elem_field.underlying())
            return t != nil and (t.kind_field == BYTE or t.kind_field == RUNE)
        }
    }
    return false
}
