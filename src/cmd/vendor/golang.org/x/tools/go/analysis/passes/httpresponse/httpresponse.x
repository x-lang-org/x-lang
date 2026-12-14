// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package httpresponse defines an Analyzer that checks for mistakes
// using HTTP responses.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/go/analysis/passes/httpresponse/httpresponse.go
module httpresponse

import go.ast
import go.types
import slices
import "golang.org/x/tools/go/analysis"
import "golang.org/x/tools/go/analysis/passes/inspect"
import "golang.org/x/tools/go/ast/inspector"
import "golang.org/x/tools/internal/typesinternal"

export const DOC = "check for mistakes using HTTP responses\n\nA common mistake when using the net/http package is to defer a function\ncall to close the http.Response Body before checking the error that\ndetermines whether the response is valid:\n\n\tresp, err := http.Head(url)\n\tdefer resp.Body.Close()\n\tif err != nil {\n\t\tlog.Fatal(err)\n\t}\n\t// (defer statement belongs here)\n\nThis checker helps uncover latent nil dereference bugs by reporting a\ndiagnostic for such mistakes."

export let analyzer = &analysis::Analyzer {
    name: "httpresponse",
    doc: DOC,
    url: "https://pkg.go.dev/golang.org/x/tools/go/analysis/passes/httpresponse",
    requires: [inspect::analyzer],
    run: run,
}

function run(mutable pass: &analysis::Pass) -> (any, Error) {
    let mutable inspect = assert_as<&inspector::Inspector>(pass.result_of[inspect::analyzer])
    if not typesinternal::imports(pass.pkg, "net/http") {
        return (nil, nil)
    }
    let node_filter: [ast::Node] = [nil as &ast::CallExpr]
    inspect.with_stack(node_filter, function(n: ast::Node, push: boolean, stack: [ast::Node]) -> boolean {
        if not push {
            return true
        }
        let call = assert_as<&ast::CallExpr>(n)
        if not is_http_func_or_method_on_client(pass.types_info, call) {
            return true
        }
        let (stmts, ncalls) = rest_of_block(stack)
        if stmts.length() < 2 {
            return true
        }
        if ncalls > 1 {
            return true
        }
        let (asg, mutable ok) = try_as<&ast::AssignStmt>(stmts[0])
        if not ok {
            return true
        }
        let resp = root_ident(asg.lhs[0])
        if resp == nil {
            return true
        }
        let mutable def: &ast::DeferStmt = nil
        (def, ok) = try_as<&ast::DeferStmt>(stmts[1])
        if not ok {
            return true
        }
        let root = root_ident(def.call.fun)
        if root == nil {
            return true
        }
        if resp.obj == root.obj {
            pass.report_rangef(root, "using %s before checking for errors", resp.name)
        }
        return true
    })
    return (nil, nil)
}

// is_http_func_or_method_on_client checks whether the given call expression is on
// either a function of the net/http package or a method of http.Client that
// returns (*http.Response, error).
function is_http_func_or_method_on_client(info: &types::Info, expr: &ast::CallExpr) -> boolean {
    let (fun, _) = try_as<&ast::SelectorExpr>(expr.fun)
    let (mutable sig, _) = try_as<&types::Signature>(info.types[fun].type)
    if sig == nil {
        return false
    }
    let mutable res = sig.results()
    if res.len() != 2 {
        return false
    }
    let (is_ptr, named) = typesinternal::receiver_named(res.at(0))
    if not is_ptr or named == nil or not typesinternal::is_type_named(named, "net/http", "Response") {
        return false
    }
    let error_type = types::universe.lookup("error").type()
    if not types::identical(res.at(1).object.type(), error_type) {
        return false
    }
    let typ = info.types[fun.x].type
    if typ == nil {
        let (id, ok) = try_as<&ast::Ident>(fun.x)
        return ok and id.name == "http"
    }
    if typesinternal::is_type_named(typ, "net/http", "Client") {
        return true
    }
    let (mutable ptr, ok) = try_as<&types::Pointer>(types::unalias(typ))
    return ok and typesinternal::is_type_named(ptr.elem(), "net/http", "Client")
}

// restOfBlock, given a traversal stack, finds the innermost containing
// block and returns the suffix of its statements starting with the current
// node, along with the number of call expressions encountered.
function rest_of_block(stack: [ast::Node]) -> ([ast::Stmt], integer) {
    let mutable ncalls: integer = 0
    for (i, n) in slices::backward(stack) {
        {
            let (b, ok) = try_as<&ast::BlockStmt>(n)
            if ok {
                for (j, v) in b.list {
                    if v == stack[i + 1] {
                        return (b.list[j..], ncalls)
                    }
                }
                break
            }
        }
        {
            let (_, ok) = try_as<&ast::CallExpr>(n)
            if ok {
                ncalls += 1
            }
        }
    }
    return (nil, 0)
}

// root_ident finds the root identifier x in a chain of selections x.y.z, or nil if not found.
function root_ident(n: ast::Node) -> &ast::Ident {
    when n is {
        &ast::SelectorExpr as n => {
            return root_ident(n.x)
        }
        &ast::Ident as n => {
            return n
        }
        _ => {
            return nil
        }
    }
}
