// Copyright 2026 The X Language Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file implements X-specific builtin method calls, channel operations,
// and named-type constructor desugaring inside types2.

// X 0.0.2 — src/cmd/compile/internal/types2/x_builtins.x
module types2

import cmd.compile.internal.syntax

function is_x_builtin_method_name(name: string) -> boolean {
    when name is {
        "length" | "capacity" | "appending" | "appending_all" | "extend" | "copy_from" | "remove" | "clear" | "close" | "receive" | "real" | "imag" | "new" | "with_capacity" | "with_length" | "with_length_and_capacity" => {
            return true
        }
    }
    return false
}

// Checker.is_x_chan_send_expr reports whether e is an X channel send call ch.send(v)
// where sel is not recorded in check.Selections.
function (mutable check: &Checker).is_x_chan_send_expr(e: syntax::Expr) -> boolean {
    let (call, mutable ok) = try_as<&syntax::CallExpr>(syntax::unparen(e))
    if not ok or call.arg_list.length() != 1 or has_dots(call) {
        return false
    }
    let (sel, _re_0_1) = try_as<&syntax::SelectorExpr>(syntax::unparen(call.fun))
    ok = _re_0_1
    if not ok or sel.sel.value != "send" {
        return false
    }
    {
        let (name, ok) = try_as<&syntax::Name>(syntax::unparen(sel.x))
        if ok {
            {
                let (_, is_pkg) = try_as<&PkgName>(check.environment.lookup(name.value))
                if is_pkg {
                    return false
                }
            }
        }
    }
    let mutable ch = Operand {}
    check.expr(nil, &ch, sel.x)
    if not ch.is_valid() {
        return false
    }
    {
        let (obj, _, indirect) = lookup_field_or_method_inner(ch.typ(), ch.mode() == VARIABLE, check.pkg, "send", false)
        if obj != nil or indirect {
            return false
        }
    }
    let (u, _) = common_under(ch.typ(), nil)
    let (_, is_chan) = try_as<&Chan>(u)
    return is_chan
}

// Checker.is_x_chan_recv_expr reports whether e is an X channel receive call ch.receive().
function (mutable check: &Checker).is_x_chan_recv_expr(e: syntax::Expr) -> boolean {
    let (call, mutable ok) = try_as<&syntax::CallExpr>(syntax::unparen(e))
    if not ok or call.arg_list.length() != 0 or has_dots(call) {
        return false
    }
    let (sel, _re_1_1) = try_as<&syntax::SelectorExpr>(syntax::unparen(call.fun))
    ok = _re_1_1
    if not ok or sel.sel.value != "receive" {
        return false
    }
    {
        let (name, ok) = try_as<&syntax::Name>(syntax::unparen(sel.x))
        if ok {
            {
                let (_, is_pkg) = try_as<&PkgName>(check.environment.lookup(name.value))
                if is_pkg {
                    return false
                }
            }
        }
    }
    let mutable ch = Operand {}
    check.expr(nil, &ch, sel.x)
    if not ch.is_valid() {
        return false
    }
    {
        let (obj, _, indirect) = lookup_field_or_method_inner(ch.typ(), ch.mode() == VARIABLE, check.pkg, "receive", false)
        if obj != nil or indirect {
            return false
        }
    }
    let (u, _) = common_under(ch.typ(), nil)
    let (_, is_chan) = try_as<&Chan>(u)
    return is_chan
}

// Checker.try_x_chan_send_stmt typechecks an X statement `ch.send(v)` on a channel.
function (mutable check: &Checker).try_x_chan_send_stmt(s: &syntax::ExprStmt) -> boolean {
    let (call, mutable ok) = try_as<&syntax::CallExpr>(syntax::unparen(s.x))
    if not ok or call.arg_list.length() != 1 or has_dots(call) {
        return false
    }
    let (sel, _re_2_1) = try_as<&syntax::SelectorExpr>(syntax::unparen(call.fun))
    ok = _re_2_1
    if not ok or sel.sel.value != "send" {
        return false
    }
    {
        let (name, ok) = try_as<&syntax::Name>(syntax::unparen(sel.x))
        if ok {
            {
                let (_, is_pkg) = try_as<&PkgName>(check.environment.lookup(name.value))
                if is_pkg {
                    return false
                }
            }
        }
    }
    let mutable ch = Operand {}
    check.expr(nil, &ch, sel.x)
    if not ch.is_valid() {
        check.use(call.arg_list...)
        return true
    }
    {
        let (obj, _, indirect) = lookup_field_or_method_inner(ch.typ(), ch.mode() == VARIABLE, check.pkg, "send", false)
        if obj != nil or indirect {
            return false
        }
    }
    let (u, _) = common_under(ch.typ(), nil)
    {
        let (_, is_chan) = try_as<&Chan>(u)
        if not is_chan {
            return false
        }
    }
    let mutable val = Operand {}
    check.generic_expr(&val, call.arg_list[0], nil)
    if not val.is_valid() {
        return true
    }
    {
        let elem = check.chan_elem(s, &ch, false)
        if elem != nil {
            check.assignment(&val, elem, "send")
        }
    }
    return true
}

// Checker.try_x_builtin_method_call intercepts X builtin method calls on values and named
// container types (e.g., s.length(), s.appending(v), m.remove(k), SliceAlias::new()),
// rewrites them into canonical Go builtin calls when no user field/method exists,
// and typechecks them.
function (mutable check: &Checker).try_x_builtin_method_call(mutable x: &Operand, mutable call: &syntax::CallExpr) -> (ExprKind, boolean) {
    {
        let (mutable name, ok) = try_as<&syntax::Name>(syntax::unparen(call.fun))
        if ok and (name.value == "__x_new__" or name.value == "__x_make__" or name.value == "__x_min__" or name.value == "__x_max__") {
            let mutable go_name = "new"
            let mutable id = NEW
            when name.value is {
                "__x_make__" => {
                    go_name = "make"
                    id = MAKE
                }
                "__x_min__" => {
                    go_name = "min"
                    id = MIN
                }
                "__x_max__" => {
                    go_name = "max"
                    id = MAX
                }
            }
            let bname = syntax::new_name(name.pos(), go_name)
            let bobj = universe.lookup(go_name)
            if bobj == nil {
                return (0, false)
            }
            check.record_use(bname, bobj)
            check.record_type_and_value(bname, BUILTIN, typ[INVALID], nil)
            call.fun = bname
            if not check.builtin(x, call, id) {
                x.invalidate()
            }
            x.expr = call
            if x.is_valid() and x.mode() != CONSTANT_ {
                check.environment.has_call_or_recv = true
            }
            return (predeclared_funcs[id].kind, true)
        }
    }
    let (mutable sel, ok) = try_as<&syntax::SelectorExpr>(syntax::unparen(call.fun))
    if not ok or not is_x_builtin_method_name(sel.sel.value) {
        return (0, false)
    }
    {
        let (name, ok) = try_as<&syntax::Name>(syntax::unparen(sel.x))
        if ok {
            {
                let (_, is_pkg) = try_as<&PkgName>(check.environment.lookup(name.value))
                if is_pkg {
                    return (0, false)
                }
            }
        }
    }
    let mutable bx = Operand {}
    check.expr_or_type(&bx, sel.x, false)
    if not bx.is_valid() {
        check.use(call.arg_list...)
        x.invalidate()
        x.expr = call
        return (STATEMENT, true)
    }
    let run_builtin = function(id: BuiltinId, go_name: string, new_args: [syntax::Expr], keep_dots: boolean) -> (ExprKind, boolean) {
        let bname = syntax::new_name(sel.sel.pos(), go_name)
        let bobj = universe.lookup(go_name)
        if bobj == nil {
            return (0, false)
        }
        check.record_use(bname, bobj)
        check.record_type_and_value(bname, BUILTIN, typ[INVALID], nil)
        call.fun = bname
        call.arg_list = new_args
        if not keep_dots {
            call.has_dots = false
        }
        if not check.builtin(x, call, id) {
            x.invalidate()
        }
        x.expr = call
        if x.is_valid() and x.mode() != CONSTANT_ {
            check.environment.has_call_or_recv = true
        }
        return (predeclared_funcs[id].kind, true)
    }
    let method = sel.sel.value
    if bx.mode() == TYPEXPR {
        {
            let (obj, _, _) = lookup_field_or_method_inner(bx.typ(), true, check.pkg, method, false)
            if obj != nil {
                return (0, false)
            }
        }
        {
            let (obj, _, _) = lookup_field_or_method_inner(new_pointer(bx.typ()), false, check.pkg, method, false)
            if obj != nil {
                return (0, false)
            }
        }
        let (u, _) = common_under(bx.typ(), nil)
        when method is {
            "new" => {
                when u is {
                    &Slice | &Map | &Chan => {
                        return run_builtin(MAKE, "make", ([syntax::Expr]) { sel.x }.extend(call.arg_list), false)
                    }
                }
            }
            "with_capacity" => {
                if call.arg_list.length() == 1 and not has_dots(call) {
                    when u is {
                        &Slice => {
                            let mutable zero = &syntax::BasicLit { value: "0", kind: syntax::INT_LIT }
                            zero.set_pos(sel.sel.pos())
                            return run_builtin(MAKE, "make", [sel.x, zero, call.arg_list[0]], false)
                        }
                        &Map | &Chan => {
                            return run_builtin(MAKE, "make", [sel.x, call.arg_list[0]], false)
                        }
                    }
                }
            }
            "with_length" => {
                if call.arg_list.length() == 1 and not has_dots(call) {
                    {
                        let (_, ok) = try_as<&Slice>(u)
                        if ok {
                            return run_builtin(MAKE, "make", [sel.x, call.arg_list[0]], false)
                        }
                    }
                }
            }
            "with_length_and_capacity" => {
                if call.arg_list.length() == 2 and not has_dots(call) {
                    {
                        let (_, ok) = try_as<&Slice>(u)
                        if ok {
                            return run_builtin(MAKE, "make", [sel.x, call.arg_list[0], call.arg_list[1]], false)
                        }
                    }
                }
            }
        }
        return (0, false)
    }
    {
        let (obj, _, indirect) = lookup_field_or_method_inner(bx.typ(), bx.mode() == VARIABLE, check.pkg, method, false)
        if obj != nil or indirect {
            return (0, false)
        }
    }
    when method is {
        "length" => {
            return run_builtin(LEN, "len", ([syntax::Expr]) { sel.x }.extend(call.arg_list), has_dots(call))
        }
        "capacity" => {
            return run_builtin(CAP, "cap", ([syntax::Expr]) { sel.x }.extend(call.arg_list), has_dots(call))
        }
        "appending" => {
            return run_builtin(APPEND, "append", ([syntax::Expr]) { sel.x }.extend(call.arg_list), true)
        }
        "appending_all" => {
            if call.arg_list.length() == 1 and not has_dots(call) {
                {
                    let (lit, ok) = try_as<&syntax::CompositeLit>(syntax::unparen(call.arg_list[0]))
                    if ok and lit.type == nil and lit.n_keys == 0 {
                        return run_builtin(APPEND, "append", ([syntax::Expr]) { sel.x }.extend(lit.elem_list), false)
                    }
                }
                call.has_dots = true
                return run_builtin(APPEND, "append", [sel.x, call.arg_list[0]], true)
            }
            return run_builtin(APPEND, "append", ([syntax::Expr]) { sel.x }.extend(call.arg_list), true)
        }
        "extend" => {
            if call.arg_list.length() == 1 and not has_dots(call) {
                call.has_dots = true
                return run_builtin(APPEND, "append", [sel.x, call.arg_list[0]], true)
            }
            return run_builtin(APPEND, "append", ([syntax::Expr]) { sel.x }.extend(call.arg_list), true)
        }
        "copy_from" => {
            return run_builtin(COPY, "copy", ([syntax::Expr]) { sel.x }.extend(call.arg_list), has_dots(call))
        }
        "remove" => {
            return run_builtin(DELETE, "delete", ([syntax::Expr]) { sel.x }.extend(call.arg_list), has_dots(call))
        }
        "clear" => {
            return run_builtin(CLEAR, "clear", ([syntax::Expr]) { sel.x }.extend(call.arg_list), has_dots(call))
        }
        "close" => {
            return run_builtin(CLOSE, "close", ([syntax::Expr]) { sel.x }.extend(call.arg_list), has_dots(call))
        }
        "real" => {
            return run_builtin(REAL, "real", ([syntax::Expr]) { sel.x }.extend(call.arg_list), has_dots(call))
        }
        "imag" => {
            return run_builtin(IMAG, "imag", ([syntax::Expr]) { sel.x }.extend(call.arg_list), has_dots(call))
        }
        "receive" => {
            let (u, _) = common_under(bx.typ(), nil)
            {
                let (_, is_chan) = try_as<&Chan>(u)
                if is_chan and call.arg_list.length() == 0 and not has_dots(call) {
                    {
                        let elem = check.chan_elem(call, &bx, true)
                        if elem != nil {
                            x.mode_ = COMMAOK
                            x.typ_ = elem
                            x.expr = call
                            check.environment.has_call_or_recv = true
                            check.record_type_and_value(call.fun, VALUE, make_sig(elem), nil)
                            return (STATEMENT, true)
                        }
                    }
                    x.invalidate()
                    x.expr = call
                    return (STATEMENT, true)
                }
            }
        }
    }
    return (0, false)
}

// Checker.is_x_type_switch_target checks whether a switch tag SwitchStmt in an X file
// uses type names in its case clauses (a type switch written without `as`).
function (mutable check: &Checker).is_x_type_switch_target(s: &syntax::SwitchStmt) -> boolean {
    if s.tag == nil {
        return false
    }
    {
        let (_, ok) = try_as<&syntax::TypeSwitchGuard>(s.tag)
        if ok {
            return false
        }
    }
    for clause in s.body {
        if clause == nil or clause.cases == nil {
            continue
        }
        let cases = syntax::unpack_list_expr(clause.cases)
        if cases.length() == 0 {
            return false
        }
        return check.looks_like_type_expr(cases[0])
    }
    return false
}

function (mutable check: &Checker).looks_like_type_expr(mutable e: syntax::Expr) -> boolean {
    e = syntax::unparen(e)
    when e is {
        &syntax::SliceType | &syntax::ArrayType | &syntax::MapType | &syntax::StructType | &syntax::InterfaceType | &syntax::ChanType | &syntax::FuncType => {
            return true
        }
        &syntax::Operation as e => {
            if e.op == syntax::MUL and e.y == nil {
                return check.looks_like_type_expr(e.x)
            }
        }
        &syntax::Name as e => {
            if e.value == "nil" {
                return false
            }
            {
                let obj = check.environment.lookup(e.value)
                if obj != nil {
                    let (_, is_type) = try_as<&TypeName>(obj)
                    return is_type
                }
            }
        }
        &syntax::SelectorExpr as e => {
            {
                let (name, ok) = try_as<&syntax::Name>(syntax::unparen(e.x))
                if ok {
                    {
                        let (mutable pname, ok) = try_as<&PkgName>(check.environment.lookup(name.value))
                        if ok {
                            {
                                let exp = pname.imported_field.scope_field.lookup(e.sel.value)
                                if exp != nil {
                                    let (_, is_type) = try_as<&TypeName>(exp)
                                    return is_type
                                }
                            }
                        }
                    }
                }
            }
        }
        &syntax::IndexExpr as e => {
            return check.looks_like_type_expr(e.x)
        }
    }
    return false
}

// Checker.infer_x_composite_lit_type infers []T or map[K]V for untyped composite literals in X files.
function (mutable check: &Checker).infer_x_composite_lit_type(e: &syntax::CompositeLit) -> Type {
    if e.elem_list.length() == 0 {
        return nil
    }
    {
        let (kv, ok) = try_as<&syntax::KeyValueExpr>(e.elem_list[0])
        if ok {
            let mutable k0 = Operand {}
            let mutable v0 = Operand {}
            check.generic_expr(&k0, kv.key, nil)
            check.generic_expr(&v0, kv.value, nil)
            if not k0.is_valid() or not v0.is_valid() {
                return nil
            }
            return new_map(default(k0.typ()), default(v0.typ()))
        }
    }
    let mutable e0 = Operand {}
    check.generic_expr(&e0, e.elem_list[0], nil)
    if not e0.is_valid() {
        return nil
    }
    let mutable elem_type = default(e0.typ())
    if is_untyped(e0.typ()) {
        for el in e.elem_list[1..] {
            let mutable ei = Operand {}
            check.generic_expr(&ei, el, nil)
            if ei.is_valid() and is_typed(ei.typ()) {
                elem_type = ei.typ()
                break
            }
        }
    }
    return new_slice(elem_type)
}

function has_untyped_composite_lit(elist: [syntax::Expr]) -> boolean {
    for e in elist {
        {
            let (lit, ok) = try_as<&syntax::CompositeLit>(syntax::unparen(e))
            if ok and lit.type == nil {
                return true
            }
        }
    }
    return false
}

function (mutable check: &Checker).x_append_expr_list(arg_list: [syntax::Expr]) -> ([&Operand], integer) {
    let nargs = arg_list.length()
    let mutable args = ([&Operand])::with_length(nargs)
    let mutable first = Operand {}
    check.expr(nil, &first, arg_list[0])
    args[0] = &first
    let mutable elem_hint: Type = nil
    if first.is_valid() {
        {
            let (elem, err) = slice_elem(&first)
            if err == nil {
                elem_hint = elem
            }
        }
    }
    {
        let mutable i = 1
        while i < nargs {
            let mutable x = Operand {}
            {
                let (lit, ok) = try_as<&syntax::CompositeLit>(syntax::unparen(arg_list[i]))
                if ok and lit.type == nil and elem_hint != nil {
                    check.raw_expr(check.new_x_target(elem_hint, "append element"), &x, arg_list[i], elem_hint, false)
                    check.exclude(&x, (1 << NOVALUE) | (1 << BUILTIN) | (1 << TYPEXPR))
                    check.single_value(&x)
                } else {
                    check.expr(nil, &x, arg_list[i])
                }
            }
            args[i] = &x
            i += 1
        }
    }
    return (args, nargs)
}

function (mutable check: &Checker).x_generic_expr_list(elist: [syntax::Expr], mutable sig: &Signature) -> ([&Operand], [[Type]]) {
    let mutable res_list: [&Operand] = nil
    let mutable targs_list: [[Type]] = nil
    if not has_untyped_composite_lit(elist) {
        return check.generic_expr_list(elist)
    }
    let param_type_for = function(i: integer) -> Type {
        let npars = sig.params_field.len()
        if sig.variadic_field and i >= npars - 1 {
            {
                let (st, ok) = try_as<&Slice>(sig.params_field.vars[npars - 1].object.typ)
                if ok {
                    return st.elem_field
                }
            }
            return nil
        }
        if i < npars {
            return sig.params_field.vars[i].object.typ
        }
        return nil
    }
    let n = elist.length()
    if n == 1 {
        let e = elist[0]
        {
            let (lit, ok) = try_as<&syntax::CompositeLit>(syntax::unparen(e))
            if ok and lit.type == nil {
                {
                    let pt = param_type_for(0)
                    if pt != nil {
                        let mutable x = Operand {}
                        check.raw_expr(check.new_x_target(pt, ""), &x, e, pt, true)
                        check.exclude(&x, (1 << NOVALUE) | (1 << BUILTIN) | (1 << TYPEXPR))
                        return ([&x], nil)
                    }
                }
            }
        }
        return check.generic_expr_list(elist)
    }
    res_list = ([&Operand])::with_length(n)
    targs_list = ([[Type]])::with_length(n)
    for (i, e) in elist {
        let mutable x = Operand {}
        {
            let (inst, _) = try_as<&syntax::IndexExpr>(e)
            if inst != nil and check.index_expr(&x, inst) {
                let targs = check.func_inst(nil, x.pos(), &x, inst, false)
                if targs != nil {
                    targs_list[i] = targs
                    x.expr = inst
                } else {
                    check.record(&x)
                }
            } else {
                {
                    let (lit, ok) = try_as<&syntax::CompositeLit>(syntax::unparen(e))
                    if ok and lit.type == nil {
                        let pt = param_type_for(i)
                        check.raw_expr(check.new_x_target(pt, ""), &x, e, pt, true)
                        check.exclude(&x, (1 << NOVALUE) | (1 << BUILTIN) | (1 << TYPEXPR))
                        check.single_value(&x)
                    } else {
                        check.generic_expr(&x, e, nil)
                    }
                }
            }
        }
        res_list[i] = &x
    }
    return (res_list, targs_list)
}
