// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package sigchanyzer defines an Analyzer that detects
// misuse of unbuffered signal as argument to signal.Notify.

// X 0.0.1 — src/cmd/vendor/golang.org/x/tools/go/analysis/passes/sigchanyzer/sigchanyzer.x
module sigchanyzer

import bytes
import slices
import embed as _
import go.ast
import go.format
import go.token
import go.types
import "golang.org/x/tools/go/analysis"
import "golang.org/x/tools/go/analysis/passes/inspect"
import "golang.org/x/tools/go/ast/inspector"
import "golang.org/x/tools/internal/analysis/analyzerutil"
import "golang.org/x/tools/internal/typesinternal"

//x:embed doc.x
let mutable doc: string

// analyzer describes sigchanyzer analysis function detector.
export let analyzer = &analysis::Analyzer {
    name: "sigchanyzer",
    doc: analyzerutil::must_extract_doc(doc, "sigchanyzer"),
    url: "https://pkg.go.dev/golang.org/x/tools/go/analysis/passes/sigchanyzer",
    requires: [inspect::analyzer],
    run: run,
}

function run(pass: &analysis::Pass) -> (any, Error) {
    if not typesinternal::imports(pass.pkg, "os/signal") {
        return (nil, nil)
    }
    let mutable inspect = assert_as<&inspector::Inspector>(pass.result_of[inspect::analyzer])
    let node_filter: [ast::Node] = [nil as &ast::CallExpr]
    inspect.preorder(node_filter, function(n: ast::Node) {
        let mutable call = assert_as<&ast::CallExpr>(n)
        if not is_signal_notify(pass.types_info, call) {
            return
        }
        let mutable chan_decl: &ast::CallExpr = nil
        when call.args[0] is {
            &ast::Ident as arg => {
                {
                    let (decl, ok) = try_as<&ast::CallExpr>(find_decl(arg))
                    if ok {
                        chan_decl = decl
                    }
                }
            }
            &ast::CallExpr as arg => {
                if is_builtin_make(pass.types_info, arg) {
                    return
                }
                chan_decl = arg
            }
        }
        if chan_decl == nil or chan_decl.args.length() != 1 {
            return
        }
        let mutable chan_decl_copy = &ast::CallExpr {}
        *chan_decl_copy = *chan_decl
        chan_decl_copy.args = slices::clone(chan_decl.args)
        chan_decl_copy.args = chan_decl_copy.args.appending(&ast::BasicLit { kind: token::INT, value: "1" })
        let mutable buf = bytes::Buffer {}
        {
            let err = format::node(&buf, token::new_file_set(), chan_decl_copy)
            if err != nil {
                return
            }
        }
        pass.report(analysis::Diagnostic {
            pos: call.pos(),
            end: call.end(),
            message: "misuse of unbuffered os.Signal channel as argument to signal.Notify",
            suggested_fixes: [analysis::SuggestedFix { message: "Change to buffer channel", text_edits: [analysis::TextEdit { pos: chan_decl.pos(), end: chan_decl.end(), new_text: buf.bytes() }] }],
        })
    })
    return (nil, nil)
}

function is_signal_notify(mutable info: &types::Info, call: &ast::CallExpr) -> boolean {
    let check = function(id: &ast::Ident) -> boolean {
        let obj = info.object_of(id)
        return obj.name() == "Notify" and obj.pkg().path() == "os/signal"
    }
    when call.fun is {
        &ast::SelectorExpr as fun => {
            return check(fun.sel)
        }
        &ast::Ident as fun => {
            {
                let (fun, ok) = try_as<&ast::SelectorExpr>(find_decl(fun))
                if ok {
                    return check(fun.sel)
                }
            }
            return false
        }
        _ => {
            return false
        }
    }
}

function find_decl(arg: &ast::Ident) -> ast::Node {
    if arg.obj == nil {
        return nil
    }
    when arg.obj.decl is {
        &ast::AssignStmt as assign => {
            if assign.lhs.length() != assign.rhs.length() {
                return nil
            }
            for (i, lhs) in assign.lhs {
                let (lid, ok) = try_as<&ast::Ident>(lhs)
                if not ok {
                    continue
                }
                if lid.obj == arg.obj {
                    return assign.rhs[i]
                }
            }
        }
        &ast::ValueSpec as vspec => {
            if vspec.names.length() != vspec.values.length() {
                return nil
            }
            for (i, name) in vspec.names {
                if name.obj == arg.obj {
                    return vspec.values[i]
                }
            }
        }
    }
    return nil
}

function is_builtin_make(mutable info: &types::Info, call: &ast::CallExpr) -> boolean {
    let typ_val = info.types[call.fun]
    if not typ_val.is_builtin() {
        return false
    }
    when call.fun is {
        &ast::Ident as fun => {
            return info.object_of(fun).name() == "make"
        }
        _ => {
            return false
        }
    }
}
