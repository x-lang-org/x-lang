// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file implements typechecking of builtin function calls.

// Translated from go1.27.5 src/cmd/compile/internal/types2/builtins.go
module types2

import cmd.compile.internal.syntax
import go.constant
import go.token
import internal.types.errors as .

// Checker.builtin type-checks a call to the built-in specified by id and
// reports whether the call is valid, with *x holding the result;
// but x.expr is not set. If the call is invalid, the result is
// false, and *x is undefined.
function (mutable check: &Checker).builtin(mutable x: &Operand, call: &syntax::CallExpr, id: BuiltinId) -> boolean {
    let arg_list = call.arg_list
    let bin = predeclared_funcs[id]
    if has_dots(call) and id != APPEND {
        check.errorf(ddd_err_pos(call), INVALID_DOT_DOT_DOT, INVALID_OP + "invalid use of ... with built-in %s", bin.name)
        check.use(arg_list...)
        return false
    }
    if id == LEN or id == CAP {
        defer function(b: boolean) {
            check.environment.has_call_or_recv = b
        }(check.environment.has_call_or_recv)
        check.environment.has_call_or_recv = false
    }
    let mutable args: [&Operand] = nil
    let mutable nargs: integer = 0
    when id is {
        MAKE | NEW | OFFSETOF | TRACE => {
            nargs = arg_list.length()
        }
        _ => {
            if id == APPEND and check.is_x_file() and arg_list.length() >= 2 and has_untyped_composite_lit(arg_list[1..]) {
                (args, nargs) = check.x_append_expr_list(arg_list)
                if nargs > 0 {
                    *x = *args[0]
                }
                break
            }
            args = check.expr_list(arg_list)
            nargs = args.length()
            for a in args {
                if not a.is_valid() {
                    return false
                }
            }
            if nargs > 0 {
                *x = *args[0]
            }
        }
    }
    {
        let mutable msg = ""
        if nargs < bin.nargs {
            msg = "not enough"
        } else if not bin.variadic and nargs > bin.nargs {
            msg = "too many"
        }
        if msg != "" {
            check.errorf(arg_err_pos(call), WRONG_ARG_COUNT, INVALID_OP + "%s arguments for %v (expected %d, found %d)", msg, call, bin.nargs, nargs)
            return false
        }
    }
    when id is {
        APPEND => {
            let (e, mutable err) = slice_elem(x)
            if err != nil {
                check.errorf(x, INVALID_APPEND, "invalid append: %s", err.format(check))
                return false
            }
            let mutable sig: &Signature = nil
            if nargs == 2 and has_dots(call) {
                {
                    let (ok, _) = x.assignable_to(check, new_slice(universe_byte), nil)
                    if ok {
                        let mutable y = args[1]
                        let mutable has_string = false
                        for (_, u) in typeset(y.typ()) {
                            {
                                let (s, _) = try_as<&Slice>(u)
                                if s != nil and identical(s.elem_field, universe_byte) {
                                } else if u != nil and is_string(u) {
                                    has_string = true
                                } else {
                                    y = nil
                                    break
                                }
                            }
                        }
                        if y != nil and has_string {
                            sig = make_sig(x.typ(), x.typ(), y.typ())
                            sig.variadic_field = true
                        }
                    }
                }
            }
            if sig == nil {
                sig = make_sig(x.typ(), x.typ(), new_slice(e))
                sig.variadic_field = true
                check.arguments(call, sig, nil, nil, args, nil)
            }
            if check.info.record_types() {
                check.record_builtin_type(call.fun, sig)
            }
            x.mode_ = VALUE
        }
        CAP | LEN => {
            let mutable mode = INVALID_inner
            let mutable val: constant::Value = nil
            when array_ptr_deref(x.typ().underlying()) is {
                &Basic as t => {
                    if is_string(t) and id == LEN {
                        if x.mode() == CONSTANT_ {
                            mode = CONSTANT_
                            val = constant::make_int64(constant::string_len(x.val))
                        } else {
                            mode = VALUE
                        }
                    }
                }
                &Array as t => {
                    mode = VALUE
                    if not check.environment.has_call_or_recv {
                        mode = CONSTANT_
                        if t.len_field >= 0 {
                            val = constant::make_int64(t.len_field)
                        } else {
                            val = constant::make_unknown()
                        }
                    }
                }
                &Slice | &Chan => {
                    mode = VALUE
                }
                &Map => {
                    if id == LEN {
                        mode = VALUE
                    }
                }
                &Interface => {
                    if not is_type_param(x.typ()) {
                        break
                    }
                    if under_is(x.typ(), function(u: Type) -> boolean {
                        when array_ptr_deref(u) is {
                            &Basic as t => {
                                if is_string(t) and id == LEN {
                                    return true
                                }
                            }
                            &Array | &Slice | &Chan => {
                                return true
                            }
                            &Map => {
                                if id == LEN {
                                    return true
                                }
                            }
                        }
                        return false
                    }) {
                        mode = VALUE
                    }
                }
            }
            if mode == INVALID_inner {
                if is_valid(x.typ().underlying()) {
                    let mutable code = INVALID_CAP
                    if id == LEN {
                        code = INVALID_LEN
                    }
                    check.errorf(x, code, INVALID_ARG + "%s for built-in %s", x, bin.name)
                }
                return false
            }
            if check.info.record_types() and mode != CONSTANT_ {
                check.record_builtin_type(call.fun, make_sig(typ[INT], x.typ()))
            }
            x.mode_ = mode
            x.typ_ = typ[INT]
            x.val = val
        }
        CLEAR => {
            check.verify_versionf(call.fun, go1_21, "clear")
            if not under_is(x.typ(), function(u: Type) -> boolean {
                when u is {
                    &Map | &Slice => {
                        return true
                    }
                }
                check.errorf(x, INVALID_CLEAR, INVALID_ARG + "cannot clear %s: argument must be (or constrained by) map or slice", x)
                return false
            }) {
                return false
            }
            x.mode_ = NOVALUE
            if check.info.record_types() {
                check.record_builtin_type(call.fun, make_sig(nil, x.typ()))
            }
        }
        CLOSE => {
            if not under_is(x.typ(), function(u: Type) -> boolean {
                let (uch, _) = try_as<&Chan>(u)
                if uch == nil {
                    check.errorf(x, INVALID_CLOSE, INVALID_OP + "cannot close non-channel %s", x)
                    return false
                }
                if uch.dir_field == RECV_ONLY {
                    check.errorf(x, INVALID_CLOSE, INVALID_OP + "cannot close receive-only channel %s", x)
                    return false
                }
                return true
            }) {
                return false
            }
            x.mode_ = NOVALUE
            if check.info.record_types() {
                check.record_builtin_type(call.fun, make_sig(nil, x.typ()))
            }
        }
        COMPLEX => {
            let mutable y = args[1]
            let mutable d = 0
            if is_untyped(x.typ()) {
                d |= 1
            }
            if is_untyped(y.typ()) {
                d |= 2
            }
            when d is {
                0 => {
                }
                1 => {
                    check.convert_untyped(x, y.typ())
                }
                2 => {
                    check.convert_untyped(y, x.typ())
                }
                3 => {
                    if x.mode() == CONSTANT_ and y.mode() == CONSTANT_ {
                        let to_float = function(mutable x: &Operand) {
                            if is_numeric(x.typ()) and constant::sign(constant::imag(x.val)) == 0 {
                                x.typ_ = typ[UNTYPED_FLOAT]
                            }
                        }
                        to_float(x)
                        to_float(y)
                    } else {
                        check.convert_untyped(x, typ[FLOAT64])
                        check.convert_untyped(y, typ[FLOAT64])
                    }
                }
            }
            if not x.is_valid() or not y.is_valid() {
                return false
            }
            if not identical(x.typ(), y.typ()) {
                check.errorf(x, INVALID_COMPLEX, INVALID_OP + "%v (mismatched types %s and %s)", call, x.typ(), y.typ())
                return false
            }
            let f = function(typ: Type) -> Type {
                assert(not is_type_param(typ))
                {
                    let (t, _) = try_as<&Basic>(typ.underlying())
                    if t != nil {
                        when t.kind_field is {
                            FLOAT32 => {
                                return typ[COMPLEX64]
                            }
                            FLOAT64 => {
                                return typ[COMPLEX128]
                            }
                            UNTYPED_FLOAT => {
                                return typ[UNTYPED_COMPLEX]
                            }
                        }
                    }
                }
                return nil
            }
            let res_typ = check.apply_type_func(f, x, id)
            if res_typ == nil {
                check.errorf(x, INVALID_COMPLEX, INVALID_ARG + "arguments have type %s, expected floating-point", x.typ())
                return false
            }
            if x.mode() == CONSTANT_ and y.mode() == CONSTANT_ {
                x.val = constant::binary_op(constant::to_float(x.val), token::ADD, constant::make_imag(constant::to_float(y.val)))
            } else {
                x.mode_ = VALUE
            }
            if check.info.record_types() and x.mode() != CONSTANT_ {
                check.record_builtin_type(call.fun, make_sig(res_typ, x.typ(), x.typ()))
            }
            x.typ_ = res_typ
        }
        COPY => {
            let (dst_e, mutable err) = slice_elem(x)
            if err != nil {
                check.errorf(x, INVALID_COPY, "invalid copy: %s", err.format(check))
                return false
            }
            let mutable y = args[1]
            let mutable special: boolean = false
            {
                let (ok, _) = x.assignable_to(check, new_slice(universe_byte), nil)
                if ok {
                    special = true
                    for (_, u) in typeset(y.typ()) {
                        {
                            let (s, _) = try_as<&Slice>(u)
                            if s != nil and identical(s.elem_field, universe_byte) {
                            } else if u != nil and is_string(u) {
                            } else {
                                special = false
                                break
                            }
                        }
                    }
                }
            }
            if not special {
                let (mutable src_e, mutable err) = slice_elem(y)
                if err != nil {
                    if not all_string(y.typ()) {
                        check.errorf(y, INVALID_COPY, "invalid copy: %s", err.format(check))
                        return false
                    }
                    src_e = universe_byte
                }
                if not identical(dst_e, src_e) {
                    check.errorf(x, INVALID_COPY, "invalid copy: arguments %s and %s have different element types %s and %s", x, y, dst_e, src_e)
                    return false
                }
            }
            if check.info.record_types() {
                check.record_builtin_type(call.fun, make_sig(typ[INT], x.typ(), y.typ()))
            }
            x.mode_ = VALUE
            x.typ_ = typ[INT]
        }
        DELETE => {
            let map_ = x.typ()
            let mutable key: Type = nil
            if not under_is(map_, function(u: Type) -> boolean {
                let (map_, _) = try_as<&Map>(u)
                if map_ == nil {
                    check.errorf(x, INVALID_DELETE, INVALID_ARG + "%s is not a map", x)
                    return false
                }
                if key != nil and not identical(map_.key_field, key) {
                    check.errorf(x, INVALID_DELETE, INVALID_ARG + "maps of %s must have identical key types", x)
                    return false
                }
                key = map_.key_field
                return true
            }) {
                return false
            }
            *x = *args[1]
            check.assignment(x, key, "argument to delete")
            if not x.is_valid() {
                return false
            }
            x.mode_ = NOVALUE
            if check.info.record_types() {
                check.record_builtin_type(call.fun, make_sig(nil, map_, key))
            }
        }
        IMAG | REAL => {
            if is_untyped(x.typ()) {
                if x.mode() == CONSTANT_ {
                    if is_numeric(x.typ()) {
                        x.typ_ = typ[UNTYPED_COMPLEX]
                    }
                } else {
                    check.convert_untyped(x, typ[COMPLEX128])
                    if not x.is_valid() {
                        return false
                    }
                }
            }
            let f = function(typ: Type) -> Type {
                assert(not is_type_param(typ))
                {
                    let (t, _) = try_as<&Basic>(typ.underlying())
                    if t != nil {
                        when t.kind_field is {
                            COMPLEX64 => {
                                return typ[FLOAT32]
                            }
                            COMPLEX128 => {
                                return typ[FLOAT64]
                            }
                            UNTYPED_COMPLEX => {
                                return typ[UNTYPED_FLOAT]
                            }
                        }
                    }
                }
                return nil
            }
            let res_typ = check.apply_type_func(f, x, id)
            if res_typ == nil {
                let mutable code = INVALID_IMAG
                if id == REAL {
                    code = INVALID_REAL
                }
                check.errorf(x, code, INVALID_ARG + "argument has type %s, expected complex type", x.typ())
                return false
            }
            if x.mode() == CONSTANT_ {
                if id == REAL {
                    x.val = constant::real(x.val)
                } else {
                    x.val = constant::imag(x.val)
                }
            } else {
                x.mode_ = VALUE
            }
            if check.info.record_types() and x.mode() != CONSTANT_ {
                check.record_builtin_type(call.fun, make_sig(res_typ, x.typ()))
            }
            x.typ_ = res_typ
        }
        MAKE => {
            let arg0 = arg_list[0]
            let t_1 = check.var_type(arg0)
            if not is_valid(t_1) {
                return false
            }
            let (u, mutable err) = common_under(t_1, function(_: Type, u: Type) -> &TypeError {
                when u is {
                    &Slice | &Map | &Chan => {
                        return nil
                    }
                    nil => {
                        return type_errorf("no specific type")
                    }
                    _ => {
                        return type_errorf("type must be slice, map, or channel")
                    }
                }
            })
            if err != nil {
                check.errorf(arg0, INVALID_MAKE, INVALID_ARG + "cannot make %s: %s", arg0, err.format(check))
                return false
            }
            let mutable min: integer = 0
            when u is {
                &Slice => {
                    min = 2
                }
                &Map | &Chan => {
                    min = 1
                }
                _ => {
                    panic("unreachable")
                }
            }
            if nargs < min or min + 1 < nargs {
                check.errorf(call, WRONG_ARG_COUNT, INVALID_OP + "%v expects %d or %d arguments; found %d", call, min, min + 1, nargs)
                return false
            }
            let mutable types: [Type] = [t_1]
            let mutable sizes: [int64] = nil
            for arg in arg_list[1..] {
                let (typ_1, size) = check.index(arg, -1)
                types = types.appending(typ_1)
                if size >= 0 {
                    sizes = sizes.appending(size)
                }
            }
            if sizes.length() == 2 and sizes[0] > sizes[1] {
                check.error(arg_list[1], SWAPPED_MAKE_ARGS, INVALID_ARG + "length and capacity swapped")
            }
            x.mode_ = VALUE
            x.typ_ = t_1
            if check.info.record_types() {
                check.record_builtin_type(call.fun, make_sig(x.typ(), types...))
            }
        }
        MAX | MIN => {
            check.verify_versionf(call.fun, go1_21, "built-in %s", bin.name)
            let mutable op = token::LSS
            if id == MAX {
                op = token::GTR
            }
            for (i, a) in args {
                if not a.is_valid() {
                    return false
                }
                if not all_ordered(a.typ()) {
                    check.errorf(a, INVALID_MIN_MAX_OPERAND, INVALID_ARG + "%s cannot be ordered", a)
                    return false
                }
                if i > 0 {
                    check.match_types(x, a)
                    if not x.is_valid() {
                        return false
                    }
                    if not identical(x.typ(), a.typ()) {
                        check.errorf(a, MISMATCHED_TYPES, INVALID_ARG + "mismatched types %s (previous argument) and %s (type of %s)", x.typ(), a.typ(), a.expr)
                        return false
                    }
                    if x.mode() == CONSTANT_ and a.mode() == CONSTANT_ {
                        if constant::compare(a.val, op, x.val) {
                            *x = *a
                        }
                    } else {
                        x.mode_ = VALUE
                    }
                }
            }
            if x.mode() != CONSTANT_ {
                x.mode_ = VALUE
                check.assignment(x, &empty_interface, "argument to built-in " + bin.name)
                if not x.is_valid() {
                    return false
                }
            }
            for a in args {
                check.update_expr_type(a.expr, x.typ(), true)
            }
            if check.info.record_types() and x.mode() != CONSTANT_ {
                let mutable types = ([Type])::with_length(nargs)
                for i in 0..<types.length() {
                    types[i] = x.typ()
                }
                check.record_builtin_type(call.fun, make_sig(x.typ(), types...))
            }
        }
        NEW => {
            let arg = arg_list[0]
            check.expr_or_type(x, arg, false)
            check.exclude(x, (1 << NOVALUE) | (1 << BUILTIN))
            when x.mode() is {
                INVALID_inner => {
                    return false
                }
                TYPEXPR => {
                    check.valid_var_type(arg, x.typ())
                }
                _ => {
                    if is_untyped(x.typ()) {
                        check.assignment(x, nil, "argument to new")
                        if not x.is_valid() {
                            return false
                        }
                        assert(is_typed(x.typ()))
                    }
                    check.verify_versionf(call.fun, go1_26, "new(%s)", arg)
                }
            }
            let t_1 = x.typ()
            x.mode_ = VALUE
            x.typ_ = new_pointer(t_1)
            if check.info.record_types() {
                check.record_builtin_type(call.fun, make_sig(x.typ(), t_1))
            }
        }
        PANIC => {
            if check.environment.sig != nil and check.environment.sig.results_field.len() > 0 {
                let mutable p = check.environment.is_panic
                if p == nil {
                    p = ({&syntax::CallExpr: boolean})::new()
                    check.environment.is_panic = p
                }
                p[call] = true
            }
            check.assignment(x, &empty_interface, "argument to panic")
            if not x.is_valid() {
                return false
            }
            x.mode_ = NOVALUE
            if check.info.record_types() {
                check.record_builtin_type(call.fun, make_sig(nil, &empty_interface))
            }
        }
        PRINT | PRINTLN => {
            let mutable params: [Type] = nil
            if nargs > 0 {
                params = ([Type])::with_length(nargs)
                for (i, a) in args {
                    check.assignment(a, nil, "argument to built-in " + predeclared_funcs[id].name)
                    if not a.is_valid() {
                        return false
                    }
                    params[i] = a.typ()
                }
            }
            x.mode_ = NOVALUE
            if check.info.record_types() {
                check.record_builtin_type(call.fun, make_sig(nil, params...))
            }
        }
        RECOVER => {
            x.mode_ = VALUE
            x.typ_ = &empty_interface
            if check.info.record_types() {
                check.record_builtin_type(call.fun, make_sig(x.typ()))
            }
        }
        ADD => {
            check.verify_versionf(call.fun, go1_17, "unsafe.Add")
            check.assignment(x, typ[UNSAFE_POINTER], "argument to unsafe.Add")
            if not x.is_valid() {
                return false
            }
            let mutable y = args[1]
            if not check.is_valid_index(y, INVALID_UNSAFE_ADD, "length", true) {
                return false
            }
            x.mode_ = VALUE
            x.typ_ = typ[UNSAFE_POINTER]
            if check.info.record_types() {
                check.record_builtin_type(call.fun, make_sig(x.typ(), x.typ(), y.typ()))
            }
        }
        ALIGNOF => {
            check.assignment(x, nil, "argument to unsafe.Alignof")
            if not x.is_valid() {
                return false
            }
            if check.has_var_size(x.typ()) {
                x.mode_ = VALUE
                if check.info.record_types() {
                    check.record_builtin_type(call.fun, make_sig(typ[UINTPTR], x.typ()))
                }
            } else {
                x.mode_ = CONSTANT_
                x.val = constant::make_int64(check.conf.alignof(x.typ()))
            }
            x.typ_ = typ[UINTPTR]
        }
        OFFSETOF => {
            let arg0 = arg_list[0]
            let (selx, _) = try_as<&syntax::SelectorExpr>(syntax::unparen(arg0))
            if selx == nil {
                check.errorf(arg0, BAD_OFFSETOF_SYNTAX, INVALID_ARG + "%s is not a selector expression", arg0)
                check.use(arg0)
                return false
            }
            check.expr(nil, x, selx.x)
            if not x.is_valid() {
                return false
            }
            let base = deref_struct_ptr(x.typ())
            let sel = selx.sel.value
            let (obj, index, indirect) = lookup_field_or_method_inner(base, false, check.pkg, sel, false)
            when obj is {
                nil => {
                    check.errorf(x, MISSING_FIELD_OR_METHOD, INVALID_ARG + "%s has no single field %s", base, sel)
                    return false
                }
                &Func => {
                    check.errorf(arg0, INVALID_OFFSETOF, INVALID_ARG + "%s is a method value", arg0)
                    return false
                }
            }
            if indirect {
                check.errorf(x, INVALID_OFFSETOF, INVALID_ARG + "field %s is embedded via a pointer in %s", sel, base)
                return false
            }
            check.record_selection(selx, FIELD_VAL, base, obj, index, false)
            {
                let mutable mode = VALUE
                if x.mode() == VARIABLE or indirect {
                    mode = VARIABLE
                }
                check.record(&Operand { mode_: mode, expr: selx, typ_: obj.type(), val: nil, id: 0 })
            }
            if check.has_var_size(base) {
                x.mode_ = VALUE
                if check.info.record_types() {
                    check.record_builtin_type(call.fun, make_sig(typ[UINTPTR], obj.type()))
                }
            } else {
                let offs = check.conf.offsetof(base, index)
                if offs < 0 {
                    check.errorf(x, TYPE_TOO_LARGE, "%s is too large", x)
                    return false
                }
                x.mode_ = CONSTANT_
                x.val = constant::make_int64(offs)
            }
            x.typ_ = typ[UINTPTR]
        }
        SIZEOF => {
            check.assignment(x, nil, "argument to unsafe.Sizeof")
            if not x.is_valid() {
                return false
            }
            if check.has_var_size(x.typ()) {
                x.mode_ = VALUE
                if check.info.record_types() {
                    check.record_builtin_type(call.fun, make_sig(typ[UINTPTR], x.typ()))
                }
            } else {
                let size = check.conf.sizeof(x.typ())
                if size < 0 {
                    check.errorf(x, TYPE_TOO_LARGE, "%s is too large", x)
                    return false
                }
                x.mode_ = CONSTANT_
                x.val = constant::make_int64(size)
            }
            x.typ_ = typ[UINTPTR]
        }
        SLICE => {
            check.verify_versionf(call.fun, go1_17, "unsafe.Slice")
            let (u, _) = common_under(x.typ(), nil)
            let (ptr, _) = try_as<&Pointer>(u)
            if ptr == nil {
                check.errorf(x, INVALID_UNSAFE_SLICE, INVALID_ARG + "%s is not a pointer", x)
                return false
            }
            let mutable y = args[1]
            if not check.is_valid_index(y, INVALID_UNSAFE_SLICE, "length", false) {
                return false
            }
            x.mode_ = VALUE
            x.typ_ = new_slice(ptr.base)
            if check.info.record_types() {
                check.record_builtin_type(call.fun, make_sig(x.typ(), ptr, y.typ()))
            }
        }
        SLICE_DATA => {
            check.verify_versionf(call.fun, go1_20, "unsafe.SliceData")
            let (u, _) = common_under(x.typ(), nil)
            let (slice, _) = try_as<&Slice>(u)
            if slice == nil {
                check.errorf(x, INVALID_UNSAFE_SLICE_DATA, INVALID_ARG + "%s is not a slice", x)
                return false
            }
            x.mode_ = VALUE
            x.typ_ = new_pointer(slice.elem_field)
            if check.info.record_types() {
                check.record_builtin_type(call.fun, make_sig(x.typ(), slice))
            }
        }
        STRING_inner => {
            check.verify_versionf(call.fun, go1_20, "unsafe.String")
            check.assignment(x, new_pointer(universe_byte), "argument to unsafe.String")
            if not x.is_valid() {
                return false
            }
            let mutable y = args[1]
            if not check.is_valid_index(y, INVALID_UNSAFE_STRING, "length", false) {
                return false
            }
            x.mode_ = VALUE
            x.typ_ = typ[STRING]
            if check.info.record_types() {
                check.record_builtin_type(call.fun, make_sig(x.typ(), new_pointer(universe_byte), y.typ()))
            }
        }
        STRING_DATA => {
            check.verify_versionf(call.fun, go1_20, "unsafe.StringData")
            check.assignment(x, typ[STRING], "argument to unsafe.StringData")
            if not x.is_valid() {
                return false
            }
            x.mode_ = VALUE
            x.typ_ = new_pointer(universe_byte)
            if check.info.record_types() {
                check.record_builtin_type(call.fun, make_sig(x.typ(), typ[STRING]))
            }
        }
        ASSERT => {
            if x.mode() != CONSTANT_ or not is_boolean(x.typ()) {
                check.errorf(x, TEST, INVALID_ARG + "%s is not a boolean constant", x)
                return false
            }
            if x.val.kind() != constant::BOOL {
                check.errorf(x, TEST, "internal error: value of %s should be a boolean constant", x)
                return false
            }
            if not constant::bool_val(x.val) {
                check.errorf(call, TEST, "%v failed", call)
            }
        }
        TRACE => {
            if nargs == 0 {
                check.dump("%v: trace() without arguments", at_pos(call))
                x.mode_ = NOVALUE
                break
            }
            let mutable t = Operand {}
            let mutable x1 = x
            for arg in arg_list {
                check.raw_expr(nil, x1, arg, nil, false)
                check.dump("%v: %s", at_pos(x1), x1)
                x1 = &t
            }
            if not x.is_valid() {
                return false
            }
        }
        _ => {
            panic("unreachable")
        }
    }
    assert(x.is_valid())
    return true
}

// slice_elem returns the slice element type for a slice operand x
// or a type error if x is not a slice (or a type set of slices).
function slice_elem(mutable x: &Operand) -> (Type, &TypeError) {
    let mutable e: Type = nil
    for (_, u) in typeset(x.typ()) {
        let (s, _) = try_as<&Slice>(u)
        if s == nil {
            if x.is_nil() {
                return (nil, type_errorf("argument must be a slice; have untyped nil"))
            } else {
                return (nil, type_errorf("argument must be a slice; have %s", x))
            }
        }
        if e == nil {
            e = s.elem_field
        } else if not identical(e, s.elem_field) {
            return (nil, type_errorf("mismatched slice element types %s and %s in %s", e, s.elem_field, x))
        }
    }
    return (e, nil)
}

// Checker.has_var_size reports if the size of type t is variable due to type parameters
// or if the type is infinitely-sized due to a cycle for which the type has not
// yet been checked.
function (mutable check: &Checker).has_var_size(t: Type) -> boolean {
    when unalias(t) is {
        &Named as t => {
            if t.state_has(HAS_VAR_SIZE) {
                return t.var_size
            }
            {
                let (i, ok) = check.obj_path_idx[t.obj_field]
                if ok {
                    let cycle = check.obj_path[i..]
                    check.cycle_error(cycle, first_in_src(cycle))
                    return true
                }
            }
            let mutable obj = t.obj_field
            check.push(obj)
            defer check.pop()
            t.unpack()
            let mutable var_size = check.has_var_size(t.rhs())
            {
                let mutable pkg = obj.object.pkg()
                if pkg != nil and pkg.path() == "simd" and obj.object.name() == "_simd" {
                    var_size = true
                }
            }
            t.mu.lock()
            defer t.mu.unlock()
            if not t.state_has(HAS_VAR_SIZE) {
                t.var_size = var_size
                t.set_state(HAS_VAR_SIZE)
            }
            return var_size
        }
        &Array as t => {
            return check.has_var_size(t.elem_field)
        }
        &Struct as t => {
            for f in t.fields {
                if check.has_var_size(f.object.typ) {
                    return true
                }
            }
        }
        &TypeParam => {
            return true
        }
    }
    return false
}

// Checker.apply_type_func applies f to x. If x is a type parameter,
// the result is a type parameter constrained by a new
// interface bound. The type bounds for that interface
// are computed by applying f to each of the type bounds
// of x. If any of these applications of f return nil,
// applyTypeFunc returns nil.
// If x is not a type parameter, the result is f(x).
function (mutable check: &Checker).apply_type_func(f: (Type) -> Type, mutable x: &Operand, id: BuiltinId) -> Type {
    {
        let (mutable tp, _) = try_as<&TypeParam>(unalias(x.typ()))
        if tp != nil {
            let mutable terms: [&Term] = nil
            if not tp.is(function(t: &Term_inner) -> boolean {
                if t == nil {
                    return false
                }
                {
                    let r = f(t.typ)
                    if r != nil {
                        terms = terms.appending(new_term(t.tilde_field, r))
                        return true
                    }
                }
                return false
            }) {
                return nil
            }
            let mutable code: Code = 0
            when id is {
                REAL => {
                    code = INVALID_REAL
                }
                IMAG => {
                    code = INVALID_IMAG
                }
                COMPLEX => {
                    code = INVALID_COMPLEX
                }
                _ => {
                    panic("unreachable")
                }
            }
            check.soft_errorf(x, code, "%s not supported as argument to built-in %s for go1.18 (see go.dev/issue/50937)", x, predeclared_funcs[id].name)
            let tpar = new_type_name(nopos, check.pkg, tp.obj_field.object.name_field, nil)
            let mutable ptyp = check.new_type_param(tpar, new_interface_type(nil, [new_union(terms)]))
            ptyp.index_field = tp.index_field
            return ptyp
        }
    }
    return f(x.typ())
}

// make_sig makes a signature for the given argument and result types.
// Default types are used for untyped arguments, and res may be nil.
function make_sig(res: Type, args: [Type]...) -> &Signature {
    let mutable list = ([&Var])::with_length(args.length())
    for (i, param) in args {
        list[i] = new_param(nopos, nil, "", default(param))
    }
    let params = new_tuple(list...)
    let mutable result: &Tuple = nil
    if res != nil {
        assert(not is_untyped(res))
        result = new_tuple(new_var_inner(RESULT_VAR, nopos, nil, "", res))
    }
    return &Signature { params_field: params, results_field: result }
}

// array_ptr_deref returns A if typ is of the form *A and A is an array;
// otherwise it returns typ.
function array_ptr_deref(typ: Type) -> Type {
    {
        let (p, ok) = try_as<&Pointer>(unalias(typ))
        if ok {
            {
                let (a, _) = try_as<&Array>(p.base.underlying())
                if a != nil {
                    return a
                }
            }
        }
    }
    return typ
}
