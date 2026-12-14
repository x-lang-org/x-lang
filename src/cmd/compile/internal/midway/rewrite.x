// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/midway/rewrite.go
module midway

import cmd.compile.internal.base
import cmd.compile.internal.syntax
import cmd.compile.internal.types2
import fmt
import internal.buildcfg
import strings

export struct Rewriter {
    pkg: &types2::Package,
    analyzer: &Analyzer,
    info: &types2::Info,
    sizes: [integer],
}

export function new_rewriter(pkg: &types2::Package, info: &types2::Info, analyzer: &Analyzer, sizes: [integer]) -> &Rewriter {
    return &Rewriter { pkg: pkg, info: info, analyzer: analyzer, sizes: sizes }
}

export function (mutable r: &Rewriter).rewrite(files: [&syntax::File]) {
    for file_ast in files {
        let mutable new_decls: [syntax::Decl] = nil
        for k in r.sizes {
            new_decls = r.generate_for_size(file_ast, k, new_decls)
        }
        r.generate_dispatchers(file_ast)
        file_ast.decl_list = file_ast.decl_list.extend(new_decls)
    }
}

function (mutable r: &Rewriter).generate_dispatchers(mutable file_ast: &syntax::File) {
    let mutable new_decls: [syntax::Decl] = nil
    let mutable change = false
    for decl in file_ast.decl_list {
        when decl is {
            &syntax::FuncDecl as d => {
                if d.name == nil {
                    new_decls = new_decls.appending(d)
                    continue
                }
                let obj = r.info.defs[d.name]
                if not r.analyzer.is_dependent_obj[obj] or r.analyzer.in_simd {
                    new_decls = new_decls.appending(d)
                    continue
                }
                let (sig, ok) = try_as<&types2::Signature>(obj.type())
                if not ok {
                    new_decls = new_decls.appending(d)
                    continue
                }
                change = true
                if r.analyzer.has_dependent_signature(sig) {
                    if base::debug.simd > 0 {
                        base::warn("%s: removing body of dependent-sig original function %v", d.decl.node.pos().string(), d.name.value)
                    }
                    d.body = r.block_of(d.decl.node.pos(), r.panic_stmt(d.decl.node.pos(), "unexpected call of original function rewritten to specialized SIMD"))
                    new_decls = new_decls.appending(d)
                    continue
                }
                d.body = r.create_dispatcher_body(d, sig)
                new_decls = new_decls.appending(d)
            }
            &syntax::VarDecl as d => {
                new_decls = new_decls.appending(d)
            }
            &syntax::TypeDecl as d => {
                new_decls = new_decls.appending(d)
            }
            _ => {
                new_decls = new_decls.appending(decl)
            }
        }
    }
    if not change {
        return
    }
    file_ast.decl_list = new_decls
    if not r.analyzer.in_simd {
        let mutable has_arch_simd = false
        let mutable simd_import: &syntax::ImportDecl = nil
        let mutable p = file_ast.node.pos()
        for decl in file_ast.decl_list {
            {
                let (mutable imp, ok) = try_as<&syntax::ImportDecl>(decl)
                if ok {
                    if imp.path.value == "\"" + ARCH_FULL_PKG + "\"" {
                        has_arch_simd = true
                        if simd_import == nil {
                            p = imp.decl.node.pos()
                        }
                    }
                    if imp.path.value == "\"" + SIMD_PKG + "\"" {
                        simd_import = imp
                        p = imp.decl.node.pos()
                    }
                }
            }
        }
        if not has_arch_simd {
            r.inject_import(file_ast, ARCH_FULL_PKG, p)
        }
        let mutable fun = &syntax::SelectorExpr { x: syntax::new_name(p, SIMD_PKG), sel: syntax::new_name(p, VECTOR_SIZE_FN) }
        fun.expr.node.set_pos(p)
        let mutable call = &syntax::CallExpr { fun: fun }
        call.expr.node.set_pos(p)
        let name = syntax::new_name(p, "_")
        let mutable var_decl = &syntax::VarDecl { name_list: [name], values: call }
        var_decl.decl.node.set_pos(p)
        file_ast.decl_list = file_ast.decl_list.appending(var_decl)
    }
}

function (r: &Rewriter).inject_import(mutable file_ast: &syntax::File, to_import: string, simd_import_pos: syntax::Pos) {
    let mutable import_decl = &syntax::ImportDecl { path: &syntax::BasicLit { value: "\"" + to_import + "\"", kind: syntax::STRING_LIT } }
    import_decl.path.expr.node.set_pos(simd_import_pos)
    import_decl.decl.node.set_pos(simd_import_pos)
    file_ast.decl_list = [import_decl].extend(file_ast.decl_list)
}

function (mutable r: &Rewriter).create_dispatcher_body(mutable d: &syntax::FuncDecl, sig: &types2::Signature) -> &syntax::BlockStmt {
    let args = function() -> [syntax::Expr] {
        let mutable args: [syntax::Expr] = nil
        if d.type.param_list != nil {
            for field in d.type.param_list {
                if field.name != nil {
                    let param_name = syntax::new_name(field.node.pos(), field.name.value)
                    args = args.appending(param_name)
                }
            }
        }
        return args
    }
    let pe = function(e: syntax::Expr) -> syntax::Expr {
        e.set_pos(d.decl.node.pos())
        return e
    }
    let ps = function(e: syntax::Stmt) -> syntax::Stmt {
        e.set_pos(d.decl.node.pos())
        return e
    }
    let mutable switch_stmt = &syntax::SwitchStmt { tag: pe(&syntax::CallExpr { fun: pe(&syntax::SelectorExpr { x: syntax::new_name(d.decl.node.pos(), SIMD_PKG), sel: syntax::new_name(d.decl.node.pos(), VECTOR_SIZE_FN) }) }), body: [] }
    let mutable emulation: syntax::Stmt = nil
    for k in r.sizes {
        let fn_name = fmt::sprintf("%s@simd%d", d.name.value, k)
        let fn_ident = syntax::new_name(d.decl.node.pos(), fn_name)
        let call_expr = pe(&syntax::CallExpr { fun: pe(fn_ident), arg_list: args() })
        let mutable call_return_stmt: syntax::Stmt = nil
        if d.type.result_list != nil and d.type.result_list.length() > 0 {
            call_return_stmt = &syntax::ReturnStmt { results: call_expr }
        } else {
            call_return_stmt = &syntax::BlockStmt { list: [ps(&syntax::ExprStmt { x: call_expr }), ps(&syntax::ReturnStmt {})], rbrace: d.decl.node.pos() }
        }
        call_return_stmt.set_pos(d.decl.node.pos())
        if k == 0 {
            let cond = pe(&syntax::CallExpr { fun: pe(&syntax::SelectorExpr { x: syntax::new_name(d.decl.node.pos(), SIMD_PKG), sel: syntax::new_name(d.decl.node.pos(), EMULATED_FN) }) })
            let (mutable block_stmt, ok) = try_as<&syntax::BlockStmt>(call_return_stmt)
            if not ok {
                block_stmt = &syntax::BlockStmt { list: [call_return_stmt], rbrace: d.decl.node.pos() }
                block_stmt.stmt.node.set_pos(d.decl.node.pos())
            }
            emulation = ps(&syntax::IfStmt { cond: cond, then: block_stmt })
            continue
        }
        let mutable case_body: [syntax::Stmt] = nil
        if emulation != nil and k == 128 {
            case_body = case_body.appending(emulation)
            emulation = nil
        }
        let mutable case_clause = &syntax::CaseClause { cases: pe(&syntax::BasicLit { kind: syntax::INT_LIT, value: fmt::sprintf("%d", k) }), body: case_body.appending(call_return_stmt) }
        case_clause.node.set_pos(d.decl.node.pos())
        switch_stmt.body = switch_stmt.body.appending(case_clause)
    }
    let panic_stmt = r.panic_stmt(d.decl.node.pos(), "unsupported vector size in simd-rewritten code")
    return r.block_of(d.decl.node.pos(), switch_stmt, panic_stmt)
}

function (r: &Rewriter).block_of(p: syntax::Pos, stmts: [syntax::Stmt]...) -> &syntax::BlockStmt {
    for s in stmts {
        s.set_pos(p)
    }
    let mutable block_stmt = &syntax::BlockStmt { list: stmts }
    block_stmt.stmt.node.set_pos(p)
    return block_stmt
}

function (r: &Rewriter).panic_stmt(p: syntax::Pos, unquoted_message: string) -> &syntax::ExprStmt {
    let pe = function(e: syntax::Expr) -> syntax::Expr {
        e.set_pos(p)
        return e
    }
    let fn_name = "panic"
    let fn_ident = pe(syntax::new_name(p, fn_name))
    let call_expr = pe(&syntax::CallExpr { fun: fn_ident, arg_list: [pe(&syntax::BasicLit { value: "\"" + unquoted_message + "\"", kind: syntax::STRING_LIT })] })
    let mutable panic_stmt = &syntax::ExprStmt { x: call_expr }
    panic_stmt.simple_stmt.stmt.node.set_pos(p)
    return panic_stmt
}

function (mutable r: &Rewriter).generate_for_size(file_ast: &syntax::File, k: integer, mutable new_decls: [syntax::Decl]) -> [syntax::Decl] {
    let mutable copier = new_deep_copier(r.pkg, r.info, k, r.analyzer, fmt::sprintf("@simd%d", k))
    for decl in file_ast.decl_list {
        if r.should_include_decl(decl) {
            let new_decl = copier.copy_decl(decl)
            new_decls = new_decls.appending(new_decl)
        }
    }
    return new_decls
}

function name_to_elem_bit_width(name: string) -> integer {
    let mutable width: integer = 0
    when name is {
        "Int8s" | "Uint8s" | "Mask8s" => {
            width = 8
        }
        "Int16s" | "Uint16s" | "Mask16s" => {
            width = 16
        }
        "Int32s" | "Uint32s" | "Float32s" | "Mask32s" => {
            width = 32
        }
        "Int64s" | "Uint64s" | "Float64s" | "Mask64s" => {
            width = 64
        }
    }
    return width
}

function (r: &Rewriter).should_include_decl(decl: syntax::Decl) -> boolean {
    if r.analyzer.in_simd {
        let the_file = decl.pos().base().filename()
        let last_slash = strings::last_index(the_file, SIMD_PKG + "/")
        let last_backslash = strings::last_index(the_file, SIMD_PKG + "\\")
        let max_slash = max(last_slash, last_backslash)
        if max_slash == -1 {
            return false
        }
        if not strings::has_prefix(the_file[max_slash..], SIMD_PKG + "/tofrom_") and not strings::has_prefix(the_file[max_slash..], SIMD_PKG + "\\tofrom_") {
            return false
        }
    }
    when decl is {
        &syntax::FuncDecl as d => {
            if d.name != nil {
                return r.analyzer.is_dependent_obj[r.info.defs[d.name]]
            }
        }
        &syntax::TypeDecl as d => {
            return r.analyzer.is_dependent_obj[r.info.defs[d.name]]
        }
        &syntax::VarDecl as d => {
            for name in d.name_list {
                if r.analyzer.is_dependent_obj[r.info.defs[name]] {
                    return true
                }
            }
        }
    }
    return false
}

// Generate an API matching the standalone compilation call
export function rewrite_wrapper(pkg: &types2::Package, info: &types2::Info, files: [&syntax::File]) -> boolean {
    if not buildcfg::experiment.flags.simd {
        return false
    }
    when buildcfg::goarch is {
        "wasm" | "amd64" | "arm64" => {
        }
        _ => {
            return false
        }
    }
    let sizes = rewrite_sizes()
    if sizes.length() == 0 {
        return false
    }
    let mutable analyzer = new_analyzer(pkg, info)
    if not analyzer.analyze(files) {
        return false
    }
    check_positions(files, "before midway")
    let mutable rewriter = new_rewriter(pkg, info, analyzer, sizes)
    rewriter.rewrite(files)
    check_positions(files, "after midway")
    return true
}
