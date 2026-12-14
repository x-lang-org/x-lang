// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/go/analysis/passes/modernize/stditerators.go
module modernize

import fmt
import go.ast
import go.token
import go.types
import "golang.org/x/tools/go/analysis"
import "golang.org/x/tools/go/ast/edge"
import "golang.org/x/tools/go/ast/inspector"
import "golang.org/x/tools/go/types/typeutil"
import "golang.org/x/tools/internal/analysis/analyzerutil"
import "golang.org/x/tools/internal/analysis/typeindex" as typeindexanalyzer
import "golang.org/x/tools/internal/astutil"
import "golang.org/x/tools/internal/stdlib"
import "golang.org/x/tools/internal/typesinternal/typeindex"

export let std_iterators_analyzer = &analysis::Analyzer {
    name: "stditerators",
    doc: analyzerutil::must_extract_doc(doc, "stditerators"),
    requires: [typeindexanalyzer::analyzer],
    run: stditerators,
    url: "https://pkg.go.dev/golang.org/x/tools/go/analysis/passes/modernize#stditerators",
}

// stditerators_table records std types that have legacy T.{Len,At}
// iteration methods as well as a newer T.All method that returns an
// iter.Seq.
let stditerators_table: [struct { pkgpath: string, typename: string, lenmethod: string, atmethod: string, itermethod: string, elemname: string, seqn: integer }; 17] = [struct { pkgpath: string, typename: string, lenmethod: string, atmethod: string, itermethod: string, elemname: string, seqn: integer } {
    pkgpath: "go/types",
    typename: "Interface",
    lenmethod: "NumEmbeddeds",
    atmethod: "EmbeddedType",
    itermethod: "EmbeddedTypes",
    elemname: "etyp",
    seqn: 1,
}, struct { pkgpath: string, typename: string, lenmethod: string, atmethod: string, itermethod: string, elemname: string, seqn: integer } {
    pkgpath: "go/types",
    typename: "Interface",
    lenmethod: "NumExplicitMethods",
    atmethod: "ExplicitMethod",
    itermethod: "ExplicitMethods",
    elemname: "method",
    seqn: 1,
}, struct { pkgpath: string, typename: string, lenmethod: string, atmethod: string, itermethod: string, elemname: string, seqn: integer } {
    pkgpath: "go/types",
    typename: "Interface",
    lenmethod: "NumMethods",
    atmethod: "Method",
    itermethod: "Methods",
    elemname: "method",
    seqn: 1,
}, struct { pkgpath: string, typename: string, lenmethod: string, atmethod: string, itermethod: string, elemname: string, seqn: integer } {
    pkgpath: "go/types",
    typename: "MethodSet",
    lenmethod: "Len",
    atmethod: "At",
    itermethod: "Methods",
    elemname: "method",
    seqn: 1,
}, struct { pkgpath: string, typename: string, lenmethod: string, atmethod: string, itermethod: string, elemname: string, seqn: integer } {
    pkgpath: "go/types",
    typename: "Named",
    lenmethod: "NumMethods",
    atmethod: "Method",
    itermethod: "Methods",
    elemname: "method",
    seqn: 1,
}, struct { pkgpath: string, typename: string, lenmethod: string, atmethod: string, itermethod: string, elemname: string, seqn: integer } {
    pkgpath: "go/types",
    typename: "Scope",
    lenmethod: "NumChildren",
    atmethod: "Child",
    itermethod: "Children",
    elemname: "child",
    seqn: 1,
}, struct { pkgpath: string, typename: string, lenmethod: string, atmethod: string, itermethod: string, elemname: string, seqn: integer } {
    pkgpath: "go/types",
    typename: "Struct",
    lenmethod: "NumFields",
    atmethod: "Field",
    itermethod: "Fields",
    elemname: "field",
    seqn: 1,
}, struct { pkgpath: string, typename: string, lenmethod: string, atmethod: string, itermethod: string, elemname: string, seqn: integer } {
    pkgpath: "go/types",
    typename: "Tuple",
    lenmethod: "Len",
    atmethod: "At",
    itermethod: "Variables",
    elemname: "v",
    seqn: 1,
}, struct { pkgpath: string, typename: string, lenmethod: string, atmethod: string, itermethod: string, elemname: string, seqn: integer } {
    pkgpath: "go/types",
    typename: "TypeList",
    lenmethod: "Len",
    atmethod: "At",
    itermethod: "Types",
    elemname: "t",
    seqn: 1,
}, struct { pkgpath: string, typename: string, lenmethod: string, atmethod: string, itermethod: string, elemname: string, seqn: integer } {
    pkgpath: "go/types",
    typename: "TypeParamList",
    lenmethod: "Len",
    atmethod: "At",
    itermethod: "TypeParams",
    elemname: "tparam",
    seqn: 1,
}, struct { pkgpath: string, typename: string, lenmethod: string, atmethod: string, itermethod: string, elemname: string, seqn: integer } {
    pkgpath: "go/types",
    typename: "Union",
    lenmethod: "Len",
    atmethod: "Term",
    itermethod: "Terms",
    elemname: "term",
    seqn: 1,
}, struct { pkgpath: string, typename: string, lenmethod: string, atmethod: string, itermethod: string, elemname: string, seqn: integer } {
    pkgpath: "reflect",
    typename: "Type",
    lenmethod: "NumField",
    atmethod: "Field",
    itermethod: "Fields",
    elemname: "field",
    seqn: 1,
}, struct { pkgpath: string, typename: string, lenmethod: string, atmethod: string, itermethod: string, elemname: string, seqn: integer } {
    pkgpath: "reflect",
    typename: "Type",
    lenmethod: "NumMethod",
    atmethod: "Method",
    itermethod: "Methods",
    elemname: "method",
    seqn: 1,
}, struct { pkgpath: string, typename: string, lenmethod: string, atmethod: string, itermethod: string, elemname: string, seqn: integer } {
    pkgpath: "reflect",
    typename: "Type",
    lenmethod: "NumIn",
    atmethod: "In",
    itermethod: "Ins",
    elemname: "in",
    seqn: 1,
}, struct { pkgpath: string, typename: string, lenmethod: string, atmethod: string, itermethod: string, elemname: string, seqn: integer } {
    pkgpath: "reflect",
    typename: "Type",
    lenmethod: "NumOut",
    atmethod: "Out",
    itermethod: "Outs",
    elemname: "out",
    seqn: 1,
}, struct { pkgpath: string, typename: string, lenmethod: string, atmethod: string, itermethod: string, elemname: string, seqn: integer } {
    pkgpath: "reflect",
    typename: "Value",
    lenmethod: "NumField",
    atmethod: "Field",
    itermethod: "Fields",
    elemname: "field",
    seqn: 2,
}, struct { pkgpath: string, typename: string, lenmethod: string, atmethod: string, itermethod: string, elemname: string, seqn: integer } {
    pkgpath: "reflect",
    typename: "Value",
    lenmethod: "NumMethod",
    atmethod: "Method",
    itermethod: "Methods",
    elemname: "method",
    seqn: 2,
}]

// stditerators suggests fixes to replace loops using Len/At-style
// iterator APIs by a range loop over an iterator. The set of
// participating types and methods is defined by [iteratorsTable].
// Pattern:
// for i := 0; i < x.Len(); i++ {
// use(x.At(i))
// }
// =>
// for elem := range x.All() {
// use(elem)
// }
// Variant:
// for i := range x.Len() { ... }
// Note: Iterators have a dynamic cost. How do we know that
// the user hasn't intentionally chosen not to use an
// iterator for that reason? We don't want to go fix to
// undo optimizations. Do we need a suppression mechanism?
// TODO(adonovan): recognize the more complex patterns that
// could make full use of both components of an iter.Seq2, e.g.
// for i := 0; i < v.NumField(); i++ {
// use(v.Field(i), v.Type().Field(i))
// }
// =>
// for structField, field := range v.Fields() {
// use(structField, field)
// }
function stditerators(pass: &analysis::Pass) -> (any, Error) {
    let mutable index = assert_as<&typeindex::Index>(pass.result_of[typeindexanalyzer::analyzer])
    let info = pass.types_info
    for row in stditerators_table {
        if within(pass, row.pkgpath) {
            continue
        }
        let len_method = index.selection(row.pkgpath, row.typename, row.lenmethod)
        let at_method = index.selection(row.pkgpath, row.typename, row.atmethod)
        let choose_name = function(cur_body: inspector::Cursor, x: ast::Expr, i: &types::Var) -> (string, &types::Var) {
            let is_var_assign = function(stmt: ast::Stmt) -> &types::Var {
                {
                    let (assign, ok) = try_as<&ast::AssignStmt>(stmt)
                    if ok and assign.tok == token::DEFINE and assign.lhs.length() == 1 and assign.rhs.length() == 1 and is<&ast::Ident>(assign.lhs[0]) {
                        {
                            let (call, ok) = try_as<&ast::CallExpr>(assign.rhs[0])
                            if ok and typeutil::callee(info, call) == at_method and astutil::equal_syntax((assert_as<&ast::SelectorExpr>(ast::unparen(call.fun))).x, x) and is<&ast::Ident>(call.args[0]) and info.uses[assert_as<&ast::Ident>(call.args[0])] == i {
                                let id = assert_as<&ast::Ident>(assign.lhs[0])
                                return assert_as<&types::Var>(info.defs[id])
                            }
                        }
                    }
                }
                return nil
            }
            let body = assert_as<&ast::BlockStmt>(cur_body.node())
            if body.list.length() > 0 {
                {
                    let mutable v = is_var_assign(body.list[0])
                    if v != nil {
                        return (v.object.name(), v)
                    }
                }
                {
                    let (ifstmt, ok) = try_as<&ast::IfStmt>(body.list[0])
                    if ok and ifstmt.init != nil {
                        {
                            let mutable v = is_var_assign(ifstmt.init)
                            if v != nil {
                                return (v.object.name(), v)
                            }
                        }
                    }
                }
            }
            let loop_count = cur_body.parent().node()
            let name = fresh_name(info, index, info.scopes[loop_count], loop_count.pos(), cur_body, cur_body, token::NO_POS, row.elemname)
            return (name, nil)
        }
        label 'next_call:
        for cur_len_call in index.calls(len_method) {
            let (mutable len_sel, ok) = try_as<&ast::SelectorExpr>(ast::unparen((assert_as<&ast::CallExpr>(cur_len_call.node())).fun))
            if not ok {
                continue
            }
            let mutable rng: analysis::Range = nil
            let mutable cur_body = inspector::Cursor {}
            let mutable index_var: &types::Var = nil
            let mutable elem_var: &types::Var = nil
            let mutable elem: string = ""
            let mutable edits: [analysis::TextEdit] = nil
            when cur_len_call.parent_edge_kind() is {
                edge::BINARY_EXPR_Y => {
                    let cur_cmp = cur_len_call.parent()
                    let cmp = assert_as<&ast::BinaryExpr>(cur_cmp.node())
                    if cmp.op != token::LSS or cur_cmp.parent_edge_kind() != edge::FOR_STMT_COND {
                        continue
                    }
                    {
                        let (id, ok) = try_as<&ast::Ident>(cmp.x)
                        if ok {
                            let mutable v = assert_as<&types::Var>(info.uses[id])
                            let cur_for = cur_cmp.parent()
                            let loop_count = assert_as<&ast::ForStmt>(cur_for.node())
                            if v != is_increment_loop(info, loop_count) {
                                continue
                            }
                            rng = astutil::range_of(loop_count.for, loop_count.post.end())
                            index_var = v
                            cur_body = cur_for.child_at(edge::FOR_STMT_BODY, -1)
                            (elem, elem_var) = choose_name(cur_body, len_sel.x, index_var)
                            let elem_prefix = cond(row.seqn == 2, "_, ", "")
                            edits = [analysis::TextEdit { pos: v.object.pos(), end: v.object.pos() + (v.object.name().length() as token::Pos), new_text: (elem_prefix + elem) as [byte] }, analysis::TextEdit { pos: (assert_as<&ast::AssignStmt>(loop_count.init)).rhs[0].pos(), end: cmp.y.pos(), new_text: "range " as [byte] }, analysis::TextEdit { pos: len_sel.sel.pos(), end: len_sel.sel.end(), new_text: row.itermethod as [byte] }, analysis::TextEdit { pos: cur_len_call.node().end(), end: loop_count.post.end() }]
                        }
                    }
                }
                edge::RANGE_STMT_X => {
                    let cur_range = cur_len_call.parent()
                    let loop_count = assert_as<&ast::RangeStmt>(cur_range.node())
                    {
                        let (id, ok) = try_as<&ast::Ident>(loop_count.key)
                        if ok and loop_count.value == nil and loop_count.tok == token::DEFINE {
                            rng = astutil::range_of(loop_count.range, loop_count.x.end())
                            index_var = assert_as<&types::Var>(info.defs[id])
                            cur_body = cur_range.child_at(edge::RANGE_STMT_BODY, -1)
                            (elem, elem_var) = choose_name(cur_body, len_sel.x, index_var)
                            let elem_prefix = cond(row.seqn == 2, "_, ", "")
                            edits = [analysis::TextEdit { pos: loop_count.key.pos(), end: loop_count.key.end(), new_text: (elem_prefix + elem) as [byte] }, analysis::TextEdit { pos: len_sel.sel.pos(), end: len_sel.sel.end(), new_text: row.itermethod as [byte] }]
                        }
                    }
                }
            }
            if index_var == nil {
                continue
            }
            for cur_use in index.uses(index_var) {
                if not cur_body.contains(cur_use) {
                    continue
                }
                {
                    let (ek, argidx) = cur_use.parent_edge()
                    if ek != edge::CALL_EXPR_ARGS or argidx != 0 {
                        continue 'next_call
                    }
                }
                let cur_at_call = cur_use.parent()
                let mutable at_call = assert_as<&ast::CallExpr>(cur_at_call.node())
                if typeutil::callee(info, at_call) != at_method {
                    continue 'next_call
                }
                let at_sel = assert_as<&ast::SelectorExpr>(ast::unparen(at_call.fun))
                if not astutil::equal_syntax(len_sel.x, at_sel.x) {
                    continue 'next_call
                }
                {
                    let obj = lookup(info, cur_at_call, elem)
                    if obj != nil and obj != elem_var and obj.pos() > index_var.object.pos() {
                        continue 'next_call
                    }
                }
                edits = edits.appending(analysis::TextEdit { pos: at_call.pos(), end: at_call.end(), new_text: elem as [byte] })
            }
            {
                let (v, err) = method_go_version(row.pkgpath, row.typename, row.itermethod)
                if err != nil {
                    panic(err)
                } else if not analyzerutil::file_uses_go_version(pass, astutil::enclosing_file(cur_len_call), v.string()) {
                    continue 'next_call
                }
            }
            pass.report(analysis::Diagnostic {
                pos: rng.pos(),
                end: rng.end(),
                message: fmt::sprintf("%s/%s loop can simplified using %s.%s iteration", row.lenmethod, row.atmethod, row.typename, row.itermethod),
                suggested_fixes: [analysis::SuggestedFix { message: fmt::sprintf("Replace %s/%s loop with %s.%s iteration", row.lenmethod, row.atmethod, row.typename, row.itermethod), text_edits: edits }],
            })
        }
    }
    return (nil, nil)
}

// method_go_version reports the version at which the method
// (pkgpath.recvtype).method appeared in the standard library.
function method_go_version(pkgpath: string, recvtype: string, method: string) -> (stdlib::Version, Error) {
    for sym in stdlib::package_symbols[pkgpath] {
        if sym.kind == stdlib::METHOD {
            let (_, recv, name) = sym.split_method()
            if recv == recvtype and name == method {
                return (sym.version, nil)
            }
        }
    }
    return (0, fmt::errorf("methodGoVersion: %s.%s.%s missing from stdlib manifest", pkgpath, recvtype, method))
}
