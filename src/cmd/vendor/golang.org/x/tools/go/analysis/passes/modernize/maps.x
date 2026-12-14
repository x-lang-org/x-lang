// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/go/analysis/passes/modernize/maps.go
module modernize

import fmt
import go.ast
import go.token
import go.types
import "golang.org/x/tools/go/analysis"
import "golang.org/x/tools/go/analysis/passes/inspect"
import "golang.org/x/tools/go/ast/inspector"
import "golang.org/x/tools/internal/analysis/analyzerutil"
import "golang.org/x/tools/internal/astutil"
import "golang.org/x/tools/internal/refactor"
import "golang.org/x/tools/internal/typeparams"
import "golang.org/x/tools/internal/typesinternal"
import "golang.org/x/tools/internal/versions"

export let maps_loop_analyzer = &analysis::Analyzer {
    name: "mapsloop",
    doc: analyzerutil::must_extract_doc(doc, "mapsloop"),
    requires: [inspect::analyzer],
    run: mapsloop,
    url: "https://pkg.go.dev/golang.org/x/tools/go/analysis/passes/modernize#mapsloop",
}

// The mapsloop pass offers to simplify a loop of map insertions:
// for k, v := range x {
// m[k] = v
// }
// by a call to go1.23's maps package. There are four variants, the
// product of two axes: whether the source x is a map or an iter.Seq2,
// and whether the destination m is a newly created map:
// maps.Copy(m, x)		(x is map)
// maps.Insert(m, x)       (x is iter.Seq2)
// m = maps.Clone(x)       (x is a non-nil map, m is a new map)
// m = maps.Collect(x)     (x is iter.Seq2, m is a new map)
// A map is newly created if the preceding statement has one of these
// forms, where M is a map type:
// m = make(M)
// m = M{}
function mapsloop(pass: &analysis::Pass) -> (any, Error) {
    if within(pass, "maps", "bytes", "runtime") {
        return (nil, nil)
    }
    let mutable info = pass.types_info
    let check = function(file: &ast::File, cur_range: inspector::Cursor, assign: &ast::AssignStmt, m: ast::Expr, x: ast::Expr) {
        let mutable tx = types::unalias(info.type_of(x))
        let mutable xmap: boolean = false
        when typeparams::core_type(tx) is {
            &types::Map => {
                xmap = true
            }
            &types::Signature => {
                let (k, v, ok) = assignable_to_iter_seq2(tx)
                if not ok {
                    return
                }
                xmap = false
                tx = types::new_map(k, v)
            }
            _ => {
                return
            }
        }
        let mutable mrhs: ast::Expr = nil
        let mutable m_assign: token::Token = 0
        {
            let (cur_prev, ok) = cur_range.prev_sibling()
            if ok {
                {
                    let (assign, ok) = try_as<&ast::AssignStmt>(cur_prev.node())
                    if ok and assign.lhs.length() == 1 and assign.rhs.length() == 1 and astutil::equal_syntax(assign.lhs[0], m) {
                        m_assign = assign.tok
                        let mutable new_map: boolean = false
                        let rhs = assign.rhs[0]
                        when ast::unparen(rhs) is {
                            &ast::CallExpr as rhs => {
                                {
                                    let (id, ok) = try_as<&ast::Ident>(ast::unparen(rhs.fun))
                                    if ok and info.uses[id] == builtin_make {
                                        new_map = true
                                    }
                                }
                            }
                            &ast::CompositeLit as rhs => {
                                if rhs.elts.length() == 0 {
                                    new_map = true
                                }
                            }
                        }
                        if new_map {
                            let trhs = info.type_of(rhs)
                            if assign.tok == token::DEFINE {
                                if types::identical(tx, trhs) {
                                    mrhs = rhs
                                }
                            } else {
                                if types::assignable_to(tx, trhs) {
                                    mrhs = rhs
                                }
                            }
                            if xmap {
                                mrhs = nil
                            }
                        }
                    }
                }
            }
        }
        let mutable func_name: string = ""
        if mrhs != nil {
            func_name = cond(xmap, "Clone", "Collect")
        } else {
            func_name = cond(xmap, "Copy", "Insert")
        }
        let rng = cur_range.node()
        let (prefix, import_edits) = refactor::add_import(info, file, "maps", "maps", func_name, rng.pos())
        let mutable new_text: [byte] = nil
        let mutable start: token::Pos = 0
        let mutable end: token::Pos = 0
        if mrhs != nil {
            let (cur_prev, _) = cur_range.prev_sibling()
            (start, end) = (cur_prev.node().pos(), rng.end())
            new_text = fmt::appendf(nil, "%s%s %s %s%s(%s)", all_comments(file, start, end), astutil::format(pass.fset, m), m_assign.string(), prefix, func_name, astutil::format(pass.fset, x))
        } else {
            (start, end) = (rng.pos(), rng.end())
            new_text = fmt::appendf(nil, "%s%s%s(%s, %s)", all_comments(file, start, end), prefix, func_name, astutil::format(pass.fset, m), astutil::format(pass.fset, x))
        }
        pass.report(analysis::Diagnostic {
            pos: assign.lhs[0].pos(),
            end: assign.lhs[0].end(),
            message: "Replace m[k]=v loop with maps." + func_name,
            suggested_fixes: [analysis::SuggestedFix { message: "Replace m[k]=v loop with maps." + func_name, text_edits: import_edits.extend([analysis::TextEdit { pos: start, end: end, new_text: new_text }]) }],
        })
    }
    for cur_file in files_using_go_version(pass, versions::GO1_23) {
        let file = assert_as<&ast::File>(cur_file.node())
        for cur_range in cur_file.preorder(nil as &ast::RangeStmt) {
            let rng = assert_as<&ast::RangeStmt>(cur_range.node())
            if rng.tok == token::DEFINE and rng.key != nil and rng.value != nil and is_assign_block(rng.body) {
                let assign = assert_as<&ast::AssignStmt>(rng.body.list[0])
                let uses_kv = function(e: ast::Expr) -> boolean {
                    let k = info.defs[assert_as<&ast::Ident>(rng.key)]
                    let v = info.defs[assert_as<&ast::Ident>(rng.value)]
                    for n in ast::preorder(e) {
                        {
                            let (id, ok) = try_as<&ast::Ident>(n)
                            if ok {
                                let obj = info.uses[id]
                                if obj != nil and (obj == k or obj == v) {
                                    return true
                                }
                            }
                        }
                    }
                    return false
                }
                {
                    let (index, ok) = try_as<&ast::IndexExpr>(assign.lhs[0])
                    if ok and assign.lhs.length() == 1 and astutil::equal_syntax(rng.key, index.index) and astutil::equal_syntax(rng.value, assign.rhs[0]) and not uses_kv(index.x) {
                        {
                            let (mutable tmap, ok) = try_as<&types::Map>(typeparams::core_type(info.type_of(index.x)))
                            if ok and types::identical(info.type_of(index), info.type_of(rng.value)) and types::identical(tmap.key(), info.type_of(rng.key)) {
                                check(file, cur_range, assign, index.x, rng.x)
                            }
                        }
                    }
                }
            }
        }
    }
    return (nil, nil)
}

// assignable_to_iter_seq2 reports whether t is assignable to
// iter.Seq[K, V] and returns K and V if so.
function assignable_to_iter_seq2(mutable t: types::Type) -> (types::Type, types::Type, boolean) {
    let k: types::Type = nil
    let v: types::Type = nil
    let ok: boolean = false
    if is<&types::Named>(t) {
        if not typesinternal::is_type_named(t, "iter", "Seq2") {
            return (k, v, ok)
        }
        t = t.underlying()
    }
    {
        let (mutable t, ok) = try_as<&types::Signature>(t)
        if ok {
            if t.params().len() == 1 and t.results().len() == 0 {
                {
                    let (mutable yield, ok) = try_as<&types::Signature>(t.params().at(0).object.type())
                    if ok {
                        if yield.params().len() == 2 and yield.results().len() == 1 and types::identical(yield.results().at(0).object.type(), builtin_bool.type()) {
                            return (yield.params().at(0).object.type(), yield.params().at(1).object.type(), true)
                        }
                    }
                }
            }
        }
    }
    return (k, v, ok)
}
