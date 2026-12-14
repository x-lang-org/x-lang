// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/midway/deepcopy.go
module midway

import fmt
import strings
import cmd.compile.internal.base
import cmd.compile.internal.syntax
import cmd.compile.internal.types2

// DeepCopier clones syntax nodes and maintains types2.Info mappings.
export struct DeepCopier {
    export vec_len: integer,
    info: &types2::Info,
    pkg: &types2::Package,
    analyzer: &Analyzer,
    suffix: string,
    vars: {&types2::Var: &types2::Var},
}

export function new_deep_copier(pkg: &types2::Package, info: &types2::Info, vec_len: integer, analyzer: &Analyzer, suffix: string) -> &DeepCopier {
    return &DeepCopier {
        vec_len: vec_len,
        info: info,
        pkg: pkg,
        analyzer: analyzer,
        suffix: suffix,
        vars: ({&types2::Var: &types2::Var})::new(),
    }
}

function (mutable c: &DeepCopier).register_def(mutable new_name: &syntax::Name, old_name: &syntax::Name) {
    if old_name == nil or new_name == nil {
        return
    }
    {
        let old_obj = c.info.defs[old_name]
        if old_obj != nil {
            {
                let (mutable val, is_var) = try_as<&types2::Var>(old_obj)
                if is_var {
                    let new_obj = types2::new_var(new_name.pos(), c.pkg, new_name.value, val.type())
                    c.vars[val] = new_obj
                    c.info.defs[new_name] = new_obj
                } else {
                    c.info.defs[new_name] = old_obj
                }
            }
        }
    }
}

function (mutable c: &DeepCopier).map_use(new_name: &syntax::Name, old_name: &syntax::Name) {
    if old_name == nil or new_name == nil {
        return
    }
    {
        let old_obj = c.info.uses[old_name]
        if old_obj != nil {
            {
                let (val, is_var) = try_as<&types2::Var>(old_obj)
                if is_var and c.vars[val] != nil {
                    c.info.uses[new_name] = c.vars[val]
                } else {
                    c.info.uses[new_name] = old_obj
                }
            }
        }
    }
}

// DeepCopier.on_name rewrites "dependent" and SIMD names to their architecture-specific version.
export function (c: &DeepCopier).on_name(mutable id: &syntax::Name) -> &syntax::Name {
    let mutable obj = c.info.uses[id]
    if obj == nil {
        obj = c.info.defs[id]
    }
    if obj == nil {
        return nil
    }
    if c.analyzer.is_dependent_method[obj] {
        return nil
    }
    if c.analyzer.is_dependent_obj[obj] or is_base_simd_type_obj(obj) {
        let new_id = syntax::new_name(id.pos(), id.value + c.suffix)
        if base::debug.simd > 0 {
            base::warn("%s: rewriting name %s to %s", id.pos().string(), id.value, new_id.value)
        }
        return new_id
    }
    return nil
}

// DeepCopier.on_name_expr rewrites references to simd.<simd type> into
// <bridge package>.<size-dependent-type>.
export function (c: &DeepCopier).on_name_expr(mutable id: &syntax::Name) -> syntax::Expr {
    let mutable obj = c.info.uses[id]
    if obj == nil {
        obj = c.info.defs[id]
    }
    if obj == nil {
        return nil
    }
    if is_base_simd_type_obj(obj) {
        let name = id.value
        let width = name_to_elem_bit_width(name)
        if width > 0 {
            let archsimd_id = syntax::new_name(id.pos(), ARCH_PKG)
            if c.vec_len == 0 {
                let mutable new_sel = &syntax::SelectorExpr { x: archsimd_id, sel: id }
                new_sel.set_pos(id.pos())
                return new_sel
            }
            let count = c.vec_len / width
            let base = name[..<name.length() - 1]
            let new_name = fmt::sprintf("%sx%d", base, count)
            let new_sel_id = syntax::new_name(id.pos(), new_name)
            let mutable new_sel = &syntax::SelectorExpr { x: archsimd_id, sel: new_sel_id }
            new_sel.set_pos(id.pos())
            return new_sel
        }
    }
    if c.analyzer.is_dependent_obj[obj] {
        let new_id = syntax::new_name(id.pos(), id.value + c.suffix)
        if base::debug.simd > 0 {
            base::warn("%s: rewriting name %s to %s", id.pos().string(), id.value, new_id.value)
        }
        return new_id
    }
    return nil
}

// DeepCopier.on_selector is looking for simd.Something, to be rewritten into
// appropriately.  Note that this will not work properly within the simd
// package because there is no "simd." selection there.
export function (c: &DeepCopier).on_selector(mutable se: &syntax::SelectorExpr) -> syntax::Expr {
    {
        let (x, ok) = try_as<&syntax::Name>(se.x)
        if ok {
            let obj = c.info.uses[x]
            {
                let (mutable pkg_name, is_pkg) = try_as<&types2::PkgName>(obj)
                if is_pkg and pkg_name.imported().path() == SIMD_PKG {
                    let mutable prefix = ""
                    let mutable name_suffix = ""
                    let mutable name = se.sel.value
                    let mutable end = name.length()
                    if strings::has_prefix(name, "Load") {
                        prefix = "Load"
                        if strings::has_suffix(name, "Part") {
                            end = strings::index(name, "Part")
                            name_suffix = "Part"
                        }
                        name = name["Load".length()..<end]
                    }
                    if strings::has_prefix(name, "Broadcast") {
                        prefix = "Broadcast"
                        name = name["Broadcast".length()..<end]
                    }
                    let width = name_to_elem_bit_width(name)
                    if width > 0 {
                        let archsimd_id = syntax::new_name(se.pos(), ARCH_PKG)
                        if c.vec_len == 0 {
                            let mutable new_sel = &syntax::SelectorExpr { x: archsimd_id, sel: se.sel }
                            new_sel.set_pos(se.pos())
                            return new_sel
                        }
                        let count = c.vec_len / width
                        let base = name[..<name.length() - 1]
                        let mutable new_name = fmt::sprintf("%sx%d", base, count)
                        new_name = prefix + new_name + name_suffix
                        let new_sel_id = syntax::new_name(se.sel.pos(), new_name)
                        let mutable new_sel = &syntax::SelectorExpr { x: archsimd_id, sel: new_sel_id }
                        new_sel.set_pos(se.pos())
                        return new_sel
                    }
                }
            }
        }
    }
    return nil
}

export function (mutable c: &DeepCopier).copy_decl(d: syntax::Decl) -> syntax::Decl {
    if d == nil {
        return nil
    }
    {
        let d = d
        when d is {
            &syntax::FuncDecl as d => {
                return c.copy_func_decl(d)
            }
            &syntax::VarDecl as d => {
                return c.copy_var_decl(d)
            }
            &syntax::TypeDecl as d => {
                return c.copy_type_decl(d)
            }
            &syntax::ConstDecl as d => {
                return c.copy_const_decl(d)
            }
            &syntax::ImportDecl as d => {
                let mutable new_d = &syntax::ImportDecl {
                    group: d.group,
                    pragma: d.pragma,
                    local_pkg_name: c.copy_name(d.local_pkg_name, false),
                    path: assert_as<&syntax::BasicLit>(c.copy_expr(d.path)),
                }
                new_d.set_pos(d.pos())
                return new_d
            }
            _ => {
                return d
            }
        }
    }
}

export function (mutable c: &DeepCopier).copy_var_decl(mutable d: &syntax::VarDecl) -> &syntax::VarDecl {
    let mutable new_d = &syntax::VarDecl { group: d.group, pragma: d.pragma, type: c.copy_expr(d.type), values: c.copy_expr(d.values) }
    new_d.set_pos(d.pos())
    for n in d.name_list {
        let new_n = c.copy_name(n, true)
        new_d.name_list = new_d.name_list.appending(new_n)
    }
    return new_d
}

export function (mutable c: &DeepCopier).copy_type_decl(mutable d: &syntax::TypeDecl) -> &syntax::TypeDecl {
    let mutable new_d = &syntax::TypeDecl {
        group: d.group,
        pragma: d.pragma,
        name: c.copy_name(d.name, true),
        t_param_list: c.copy_field_list(d.t_param_list),
        alias: d.alias,
        type: c.copy_expr(d.type),
    }
    new_d.set_pos(d.pos())
    return new_d
}

export function (mutable c: &DeepCopier).copy_const_decl(mutable d: &syntax::ConstDecl) -> &syntax::ConstDecl {
    let mutable new_d = &syntax::ConstDecl { group: d.group, pragma: d.pragma, type: c.copy_expr(d.type), values: c.copy_expr(d.values) }
    new_d.set_pos(d.pos())
    for n in d.name_list {
        new_d.name_list = new_d.name_list.appending(c.copy_name(n, true))
    }
    return new_d
}

export function (mutable c: &DeepCopier).copy_func_decl(mutable d: &syntax::FuncDecl) -> &syntax::FuncDecl {
    let mutable new_d = &syntax::FuncDecl {
        pragma: d.pragma,
        recv: c.copy_field(d.recv),
        name: c.copy_name(d.name, true),
        t_param_list: c.copy_field_list(d.t_param_list),
        type: assert_as<&syntax::FuncType>(c.copy_expr(d.type)),
    }
    new_d.set_pos(d.pos())
    {
        let (mutable old_func_obj, ok) = try_as<&types2::Func>(c.info.defs[d.name])
        if ok {
            let new_func_obj = types2::new_func(new_d.name.pos(), c.pkg, new_d.name.value, assert_as<&types2::Signature>(old_func_obj.type()))
            c.info.defs[new_d.name] = new_func_obj
        }
    }
    new_d.body = c.copy_block_stmt(d.body)
    return new_d
}

export function (mutable c: &DeepCopier).copy_name(mutable id: &syntax::Name, is_def: boolean) -> &syntax::Name {
    if id == nil {
        return nil
    }
    {
        let mutable match = c.on_name(id)
        if match != nil {
            match.set_pos(id.pos())
            if is_def {
                c.register_def(match, id)
            } else {
                c.map_use(match, id)
            }
            return match
        }
    }
    let new_id = syntax::new_name(id.pos(), id.value)
    if is_def {
        c.register_def(new_id, id)
    } else {
        c.map_use(new_id, id)
    }
    return new_id
}

export function (mutable c: &DeepCopier).copy_name_expr(mutable id: &syntax::Name) -> syntax::Expr {
    if not c.analyzer.in_simd {
        return c.copy_name(id, false)
    }
    if id == nil {
        return nil
    }
    {
        let match = c.on_name_expr(id)
        if match != nil {
            match.set_pos(id.pos())
            {
                let (n, ok) = try_as<&syntax::Name>(match)
                if ok {
                    c.map_use(n, id)
                }
            }
            return match
        }
    }
    let new_id = syntax::new_name(id.pos(), id.value)
    c.map_use(new_id, id)
    return new_id
}

export function (mutable c: &DeepCopier).copy_expr(e: syntax::Expr) -> syntax::Expr {
    if e == nil {
        return nil
    }
    let mutable new_e: syntax::Expr = nil
    {
        let e = e
        when e is {
            &syntax::Name as e => {
                return c.copy_name_expr(e)
            }
            &syntax::BasicLit as e => {
                let new_lit = &syntax::BasicLit { value: e.value, kind: e.kind, bad: e.bad }
                new_e = new_lit
            }
            &syntax::CompositeLit as e => {
                let mutable new_lit = &syntax::CompositeLit { type: c.copy_expr(e.type), n_keys: e.n_keys, rbrace: e.rbrace }
                for el in e.elem_list {
                    new_lit.elem_list = new_lit.elem_list.appending(c.copy_expr(el))
                }
                new_e = new_lit
            }
            &syntax::KeyValueExpr as e => {
                new_e = &syntax::KeyValueExpr { key: c.copy_expr(e.key), value: c.copy_expr(e.value) }
            }
            &syntax::FuncLit as e => {
                new_e = &syntax::FuncLit { type: assert_as<&syntax::FuncType>(c.copy_expr(e.type)), body: c.copy_block_stmt(e.body) }
            }
            &syntax::ParenExpr as e => {
                new_e = &syntax::ParenExpr { x: c.copy_expr(e.x) }
            }
            &syntax::SelectorExpr as e => {
                {
                    let sub = c.on_selector(e)
                    if sub != nil {
                        sub.set_pos(e.pos())
                        {
                            let sel = c.info.selections[e]
                            if sel != nil {
                                c.info.selections[assert_as<&syntax::SelectorExpr>(sub)] = sel
                            }
                        }
                        return sub
                    }
                }
                let new_sel = &syntax::SelectorExpr { x: c.copy_expr(e.x), sel: c.copy_name(e.sel, false) }
                {
                    let sel = c.info.selections[e]
                    if sel != nil {
                        c.info.selections[new_sel] = sel
                    }
                }
                new_e = new_sel
            }
            &syntax::IndexExpr as e => {
                new_e = &syntax::IndexExpr { x: c.copy_expr(e.x), index: c.copy_expr(e.index) }
            }
            &syntax::SliceExpr as e => {
                new_e = &syntax::SliceExpr { x: c.copy_expr(e.x), index: ([syntax::Expr; 3]) { c.copy_expr(e.index[0]), c.copy_expr(e.index[1]), c.copy_expr(e.index[2]) }, full: e.full }
            }
            &syntax::AssertExpr as e => {
                new_e = &syntax::AssertExpr { x: c.copy_expr(e.x), type: c.copy_expr(e.type) }
            }
            &syntax::TypeSwitchGuard as e => {
                new_e = &syntax::TypeSwitchGuard { lhs: c.copy_name(e.lhs, true), x: c.copy_expr(e.x) }
            }
            &syntax::Operation as e => {
                new_e = &syntax::Operation { op: e.op, x: c.copy_expr(e.x), y: c.copy_expr(e.y) }
            }
            &syntax::CallExpr as e => {
                let mutable new_call = &syntax::CallExpr { fun: c.copy_expr(e.fun), has_dots: e.has_dots }
                for a in e.arg_list {
                    new_call.arg_list = new_call.arg_list.appending(c.copy_expr(a))
                }
                new_e = new_call
            }
            &syntax::ListExpr as e => {
                let mutable new_list = &syntax::ListExpr {}
                for el in e.elem_list {
                    new_list.elem_list = new_list.elem_list.appending(c.copy_expr(el))
                }
                new_e = new_list
            }
            &syntax::ArrayType as e => {
                new_e = &syntax::ArrayType { len: c.copy_expr(e.len), elem: c.copy_expr(e.elem) }
            }
            &syntax::SliceType as e => {
                new_e = &syntax::SliceType { elem: c.copy_expr(e.elem) }
            }
            &syntax::DotsType as e => {
                new_e = &syntax::DotsType { elem: c.copy_expr(e.elem) }
            }
            &syntax::StructType as e => {
                new_e = &syntax::StructType { field_list: c.copy_field_list(e.field_list), tag_list: e.tag_list }
            }
            &syntax::InterfaceType as e => {
                new_e = &syntax::InterfaceType { method_list: c.copy_field_list(e.method_list) }
            }
            &syntax::FuncType as e => {
                new_e = &syntax::FuncType { param_list: c.copy_field_list(e.param_list), result_list: c.copy_field_list(e.result_list) }
            }
            &syntax::MapType as e => {
                new_e = &syntax::MapType { key: c.copy_expr(e.key), value: c.copy_expr(e.value) }
            }
            &syntax::ChanType as e => {
                new_e = &syntax::ChanType { dir: e.dir, elem: c.copy_expr(e.elem) }
            }
            &syntax::BadExpr => {
                new_e = &syntax::BadExpr {}
            }
            _ => {
                new_e = e
            }
        }
    }
    new_e.set_pos(e.pos())
    return new_e
}

export function (mutable c: &DeepCopier).copy_stmt(s: syntax::Stmt) -> syntax::Stmt {
    if s == nil {
        return nil
    }
    let mutable new_s: syntax::Stmt = nil
    {
        let s = s
        when s is {
            &syntax::DeclStmt as s => {
                let mutable new_decl_list = ([syntax::Decl])::with_length(s.decl_list.length())
                for (i, v) in s.decl_list {
                    new_decl_list[i] = c.copy_decl(v)
                }
                new_s = &syntax::DeclStmt { decl_list: new_decl_list }
            }
            &syntax::ExprStmt as s => {
                new_s = &syntax::ExprStmt { x: c.copy_expr(s.x) }
            }
            &syntax::SendStmt as s => {
                new_s = &syntax::SendStmt { chan: c.copy_expr(s.chan), value: c.copy_expr(s.value) }
            }
            &syntax::AssignStmt as s => {
                new_s = &syntax::AssignStmt { op: s.op, lhs: c.copy_expr(s.lhs), rhs: c.copy_expr(s.rhs) }
            }
            &syntax::ReturnStmt as s => {
                new_s = &syntax::ReturnStmt { results: c.copy_expr(s.results) }
            }
            &syntax::BranchStmt as s => {
                new_s = &syntax::BranchStmt { tok: s.tok, label: c.copy_name(s.label, false), target: nil }
            }
            &syntax::CallStmt as s => {
                new_s = &syntax::CallStmt { tok: s.tok, call: c.copy_expr(s.call), defer_at: c.copy_expr(s.defer_at) }
            }
            &syntax::IfStmt as s => {
                new_s = &syntax::IfStmt {
                    init: c.copy_simple_stmt(s.init),
                    cond: c.copy_expr(s.cond),
                    then: c.copy_block_stmt(s.then),
                    else: c.copy_stmt(s.else),
                }
            }
            &syntax::ForStmt as s => {
                new_s = &syntax::ForStmt {
                    init: c.copy_simple_stmt(s.init),
                    cond: c.copy_expr(s.cond),
                    post: c.copy_simple_stmt(s.post),
                    body: c.copy_block_stmt(s.body),
                }
            }
            &syntax::SwitchStmt as s => {
                new_s = &syntax::SwitchStmt {
                    init: c.copy_simple_stmt(s.init),
                    tag: c.copy_expr(s.tag),
                    body: c.copy_case_clauses(s.body),
                    rbrace: s.rbrace,
                }
            }
            &syntax::SelectStmt as s => {
                new_s = &syntax::SelectStmt { body: c.copy_comm_clauses(s.body), rbrace: s.rbrace }
            }
            &syntax::EmptyStmt => {
                new_s = &syntax::EmptyStmt {}
            }
            &syntax::LabeledStmt as s => {
                new_s = &syntax::LabeledStmt { label: c.copy_name(s.label, true), stmt: c.copy_stmt(s.stmt) }
            }
            &syntax::BlockStmt as s => {
                return c.copy_block_stmt(s)
            }
            _ => {
                new_s = s
            }
        }
    }
    new_s.set_pos(s.pos())
    return new_s
}

export function (mutable c: &DeepCopier).copy_simple_stmt(s: syntax::SimpleStmt) -> syntax::SimpleStmt {
    if s == nil {
        return nil
    }
    {
        let s = s
        when s is {
            &syntax::RangeClause as s => {
                let mutable new_s = &syntax::RangeClause { def: s.def, x: c.copy_expr(s.x) }
                {
                    let (list, ok) = try_as<&syntax::ListExpr>(s.lhs)
                    if ok and s.def {
                        let mutable new_list = &syntax::ListExpr {}
                        for el in list.elem_list {
                            {
                                let (id, ok) = try_as<&syntax::Name>(el)
                                if ok {
                                    new_list.elem_list = new_list.elem_list.appending(c.copy_name(id, true))
                                } else {
                                    new_list.elem_list = new_list.elem_list.appending(c.copy_expr(el))
                                }
                            }
                        }
                        new_s.lhs = new_list
                    } else {
                        {
                            let (id, ok) = try_as<&syntax::Name>(s.lhs)
                            if ok and s.def {
                                new_s.lhs = c.copy_name(id, true)
                            } else {
                                new_s.lhs = c.copy_expr(s.lhs)
                            }
                        }
                    }
                }
                new_s.lhs.set_pos(s.lhs.pos())
                new_s.set_pos(s.pos())
                return new_s
            }
            &syntax::AssignStmt as s => {
                let mutable is_def = false
                {
                    let (list, ok) = try_as<&syntax::ListExpr>(s.lhs)
                    if ok {
                        for el in list.elem_list {
                            {
                                let (id, ok) = try_as<&syntax::Name>(el)
                                if ok and c.info.defs[id] != nil {
                                    is_def = true
                                    break
                                }
                            }
                        }
                    } else {
                        {
                            let (id, ok) = try_as<&syntax::Name>(s.lhs)
                            if ok and c.info.defs[id] != nil {
                                is_def = true
                            }
                        }
                    }
                }
                let mutable new_s = &syntax::AssignStmt { op: s.op, rhs: c.copy_expr(s.rhs) }
                if is_def {
                    {
                        let (list, ok) = try_as<&syntax::ListExpr>(s.lhs)
                        if ok {
                            let mutable new_list = &syntax::ListExpr {}
                            for el in list.elem_list {
                                {
                                    let (id, ok) = try_as<&syntax::Name>(el)
                                    if ok and c.info.defs[id] != nil {
                                        new_list.elem_list = new_list.elem_list.appending(c.copy_name(id, true))
                                    } else {
                                        new_list.elem_list = new_list.elem_list.appending(c.copy_expr(el))
                                    }
                                }
                            }
                            new_s.lhs = new_list
                        } else {
                            {
                                let (id, ok) = try_as<&syntax::Name>(s.lhs)
                                if ok {
                                    new_s.lhs = c.copy_name(id, true)
                                }
                            }
                        }
                    }
                } else {
                    new_s.lhs = c.copy_expr(s.lhs)
                }
                new_s.lhs.set_pos(s.lhs.pos())
                new_s.set_pos(s.pos())
                return new_s
            }
            _ => {
                return assert_as<syntax::SimpleStmt>(c.copy_stmt(s))
            }
        }
    }
}

export function (mutable c: &DeepCopier).copy_case_clauses(list: [&syntax::CaseClause]) -> [&syntax::CaseClause] {
    let mutable new_list: [&syntax::CaseClause] = nil
    for cc in list {
        let mutable new_c = &syntax::CaseClause { cases: c.copy_expr(cc.cases), colon: cc.colon }
        for b in cc.body {
            new_c.body = new_c.body.appending(c.copy_stmt(b))
        }
        new_c.set_pos(cc.pos())
        new_list = new_list.appending(new_c)
    }
    return new_list
}

export function (mutable c: &DeepCopier).copy_comm_clauses(list: [&syntax::CommClause]) -> [&syntax::CommClause] {
    let mutable new_list: [&syntax::CommClause] = nil
    for cc in list {
        let mutable new_c = &syntax::CommClause { comm: c.copy_simple_stmt(cc.comm), colon: cc.colon }
        for b in cc.body {
            new_c.body = new_c.body.appending(c.copy_stmt(b))
        }
        new_c.set_pos(cc.pos())
        new_list = new_list.appending(new_c)
    }
    return new_list
}

export function (mutable c: &DeepCopier).copy_block_stmt(mutable b: &syntax::BlockStmt) -> &syntax::BlockStmt {
    if b == nil {
        return nil
    }
    let mutable new_b = &syntax::BlockStmt { rbrace: b.rbrace }
    for s in b.list {
        new_b.list = new_b.list.appending(c.copy_stmt(s))
    }
    new_b.set_pos(b.pos())
    return new_b
}

export function (mutable c: &DeepCopier).copy_field_list(f: [&syntax::Field]) -> [&syntax::Field] {
    if f == nil {
        return nil
    }
    let mutable new_f: [&syntax::Field] = nil
    for field in f {
        new_f = new_f.appending(c.copy_field(field))
    }
    return new_f
}

export function (mutable c: &DeepCopier).copy_field(mutable f: &syntax::Field) -> &syntax::Field {
    if f == nil {
        return nil
    }
    let mutable new_f = &syntax::Field { name: c.copy_name(f.name, true), type: c.copy_expr(f.type) }
    new_f.set_pos(f.pos())
    return new_f
}
