// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package unusedresult defines an analyzer that checks for unused
// results of calls to certain functions.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/go/analysis/passes/unusedresult/unusedresult.go
module unusedresult

import embed as _
import go.ast
import go.token
import go.types
import sort
import strings
import "golang.org/x/tools/go/analysis"
import "golang.org/x/tools/go/analysis/passes/inspect"
import "golang.org/x/tools/go/ast/inspector"
import "golang.org/x/tools/go/types/typeutil"
import "golang.org/x/tools/internal/analysis/analyzerutil"
import "golang.org/x/tools/internal/astutil"

//go:embed doc.go
let mutable doc: string = ""

export let mutable analyzer = &analysis::Analyzer {
    name: "unusedresult",
    doc: analyzerutil::must_extract_doc(doc, "unusedresult"),
    url: "https://pkg.go.dev/golang.org/x/tools/go/analysis/passes/unusedresult",
    requires: [inspect::analyzer],
    run: run,
}

// flags
let mutable funcs: StringSetFlag = nil

let mutable string_methods: StringSetFlag = nil

function init() {
    funcs = {
        "context.WithCancel": true,
        "context.WithDeadline": true,
        "context.WithTimeout": true,
        "context.WithValue": true,
        "errors.New": true,
        "fmt.Append": true,
        "fmt.Appendf": true,
        "fmt.Appendln": true,
        "fmt.Errorf": true,
        "fmt.Sprint": true,
        "fmt.Sprintf": true,
        "fmt.Sprintln": true,
        "maps.All": true,
        "maps.Clone": true,
        "maps.Collect": true,
        "maps.Equal": true,
        "maps.EqualFunc": true,
        "maps.Keys": true,
        "maps.Values": true,
        "slices.All": true,
        "slices.AppendSeq": true,
        "slices.Backward": true,
        "slices.BinarySearch": true,
        "slices.BinarySearchFunc": true,
        "slices.Chunk": true,
        "slices.Clip": true,
        "slices.Clone": true,
        "slices.Collect": true,
        "slices.Compact": true,
        "slices.CompactFunc": true,
        "slices.Compare": true,
        "slices.CompareFunc": true,
        "slices.Concat": true,
        "slices.Contains": true,
        "slices.ContainsFunc": true,
        "slices.Delete": true,
        "slices.DeleteFunc": true,
        "slices.Equal": true,
        "slices.EqualFunc": true,
        "slices.Grow": true,
        "slices.Index": true,
        "slices.IndexFunc": true,
        "slices.Insert": true,
        "slices.IsSorted": true,
        "slices.IsSortedFunc": true,
        "slices.Max": true,
        "slices.MaxFunc": true,
        "slices.Min": true,
        "slices.MinFunc": true,
        "slices.Repeat": true,
        "slices.Replace": true,
        "slices.Sorted": true,
        "slices.SortedFunc": true,
        "slices.SortedStableFunc": true,
        "slices.Values": true,
        "sort.Reverse": true,
    }
    analyzer.flags.var(&funcs, "funcs", "comma-separated list of functions whose results must be used")
    string_methods.set("Error,String")
    analyzer.flags.var(&string_methods, "stringmethods", "comma-separated list of names of methods of type func() string whose results must be used")
}

function run(mutable pass: &analysis::Pass) -> (any, Error) {
    let mutable inspect = assert_as<&inspector::Inspector>(pass.result_of[inspect::analyzer])
    let mutable pkg_funcs = ({[string; 2]: boolean})::with_capacity(funcs.length())
    for s in funcs.keys() {
        {
            let i = strings::last_index_byte(s, '.')
            if i > 0 {
                pkg_funcs[[s[..<i], s[i + 1..]]] = true
            }
        }
    }
    let node_filter: [ast::Node] = [nil as &ast::ExprStmt]
    inspect.preorder(node_filter, function(n: ast::Node) {
        let (mutable call, mutable ok) = try_as<&ast::CallExpr>(ast::unparen((assert_as<&ast::ExprStmt>(n)).x))
        if not ok {
            return
        }
        let mutable fn: &types::Func = nil
        (fn, ok) = try_as<&types::Func>(typeutil::callee(pass.types_info, call))
        if not ok {
            return
        }
        {
            let mutable sig = fn.signature()
            if sig.recv() != nil {
                if types::identical(sig, sig_no_args_string_result) {
                    if string_methods[fn.object.name()] {
                        pass.report_rangef(astutil::range_of(call.pos(), call.lparen), "result of (%s).%s call not used", sig.recv().object.type(), fn.object.name())
                    }
                }
            } else {
                if pkg_funcs[[fn.pkg().path(), fn.object.name()]] {
                    pass.report_rangef(astutil::range_of(call.pos(), call.lparen), "result of %s.%s call not used", fn.pkg().path(), fn.object.name())
                }
            }
        }
    })
    return (nil, nil)
}

// func() string
let sig_no_args_string_result = types::new_signature_type(nil, nil, nil, nil, types::new_tuple(types::new_param(token::NO_POS, nil, "", types::typ[types::STRING])), false)

type StringSetFlag = {string: boolean}

export function (ss: &StringSetFlag).string() -> string {
    let mutable items: [string] = nil
    for item in (*ss).keys() {
        items = items.appending(item)
    }
    sort::strings(items)
    return strings::join(items, ",")
}

export function (mutable ss: &StringSetFlag).set(s: string) -> Error {
    let mutable m = ({string: boolean})::new()
    if s != "" {
        for name in strings::split_seq(s, ",") {
            if name == "" {
                continue
            }
            m[name] = true
        }
    }
    *ss = m
    return nil
}
