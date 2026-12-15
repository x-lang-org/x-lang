// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/cmd/vendor/golang.org/x/tools/go/analysis/passes/stdmethods/stdmethods.x
module stdmethods

import embed as _
import go.ast
import go.types
import strings
import "golang.org/x/tools/go/analysis"
import "golang.org/x/tools/go/analysis/passes/inspect"
import "golang.org/x/tools/go/ast/inspector"
import "golang.org/x/tools/internal/analysis/analyzerutil"

//x:embed doc.go
let mutable doc: string

export let analyzer = &analysis::Analyzer {
    name: "stdmethods",
    doc: analyzerutil::must_extract_doc(doc, "stdmethods"),
    url: "https://pkg.go.dev/golang.org/x/tools/go/analysis/passes/stdmethods",
    requires: [inspect::analyzer],
    run: run,
}

// canonical_methods lists the input and output types for Go methods
// that are checked using dynamic interface checks. Because the
// checks are dynamic, such methods would not cause a compile error
// if they have the wrong signature: instead the dynamic check would
// fail, sometimes mysteriously. If a method is found with a name listed
// here but not the input/output types listed here, vet complains.
// A few of the canonical methods have very common names.
// For example, a type might implement a Scan method that
// has nothing to do with fmt.Scanner, but we still want to check
// the methods that are intended to implement fmt.Scanner.
// To do that, the arguments that have a = prefix are treated as
// signals that the canonical meaning is intended: if a Scan
// method doesn't have a fmt.ScanState as its first argument,
// we let it go. But if it does have a fmt.ScanState, then the
// rest has to match.
let canonical_methods: {string: struct { args: [string], results: [string] }} = {
    "As": struct { args: [string], results: [string] } { args: ["any"], results: ["bool"] },
    "Format": struct { args: [string], results: [string] } { args: ["=fmt.State", "rune"], results: ([string])::with_length(0) },
    "GobDecode": struct { args: [string], results: [string] } { args: ["[]byte"], results: ["error"] },
    "GobEncode": struct { args: [string], results: [string] } { args: ([string])::with_length(0), results: ["[]byte", "error"] },
    "Is": struct { args: [string], results: [string] } { args: ["error"], results: ["bool"] },
    "MarshalJSON": struct { args: [string], results: [string] } { args: ([string])::with_length(0), results: ["[]byte", "error"] },
    "MarshalXML": struct { args: [string], results: [string] } { args: ["*xml.Encoder", "xml.StartElement"], results: ["error"] },
    "ReadByte": struct { args: [string], results: [string] } { args: ([string])::with_length(0), results: ["byte", "error"] },
    "ReadFrom": struct { args: [string], results: [string] } { args: ["=io.Reader"], results: ["int64", "error"] },
    "ReadRune": struct { args: [string], results: [string] } { args: ([string])::with_length(0), results: ["rune", "int", "error"] },
    "Scan": struct { args: [string], results: [string] } { args: ["=fmt.ScanState", "rune"], results: ["error"] },
    "Seek": struct { args: [string], results: [string] } { args: ["=int64", "int"], results: ["int64", "error"] },
    "UnmarshalJSON": struct { args: [string], results: [string] } { args: ["[]byte"], results: ["error"] },
    "UnmarshalXML": struct { args: [string], results: [string] } { args: ["*xml.Decoder", "xml.StartElement"], results: ["error"] },
    "UnreadByte": struct { args: [string], results: [string] } { args: ([string])::with_length(0), results: ["error"] },
    "UnreadRune": struct { args: [string], results: [string] } { args: ([string])::with_length(0), results: ["error"] },
    "Unwrap": struct { args: [string], results: [string] } { args: ([string])::with_length(0), results: ["error"] },
    "WriteByte": struct { args: [string], results: [string] } { args: ["byte"], results: ["error"] },
    "WriteTo": struct { args: [string], results: [string] } { args: ["=io.Writer"], results: ["int64", "error"] },
}

function run(pass: &analysis::Pass) -> (any, Error) {
    let mutable inspect = assert_as<&inspector::Inspector>(pass.result_of[inspect::analyzer])
    let node_filter: [ast::Node] = [nil as &ast::FuncDecl, nil as &ast::InterfaceType]
    inspect.preorder(node_filter, function(n: ast::Node) {
        when n is {
            &ast::FuncDecl as n => {
                if n.recv != nil {
                    canonical_method(pass, n.name)
                }
            }
            &ast::InterfaceType as n => {
                for field in n.methods.list {
                    for id in field.names {
                        canonical_method(pass, id)
                    }
                }
            }
        }
    })
    return (nil, nil)
}

function canonical_method(mutable pass: &analysis::Pass, id: &ast::Ident) {
    let (expect, ok) = canonical_methods[id.name]
    if not ok {
        return
    }
    let mutable sign = assert_as<&types::Signature>(pass.types_info.defs[id].type())
    let mutable args = sign.params()
    let mutable results = sign.results()
    if id.name == "WriteTo" and args.len() > 1 {
        return
    }
    if id.name == "Is" or id.name == "As" or id.name == "Unwrap" {
        {
            let mutable recv = sign.recv()
            if recv == nil or not implements_error(recv.type()) {
                return
            }
        }
    }
    if id.name == "Unwrap" {
        if args.len() == 0 and results.len() == 1 {
            let t = type_string(results.at(0).type())
            if t == "error" or t == "[]error" {
                return
            }
        }
        pass.report_rangef(id, "method Unwrap() should have signature Unwrap() error or Unwrap() []error")
        return
    }
    if not match_params(expect.args, args, "=") or not match_params(expect.results, results, "=") {
        return
    }
    if not match_params(expect.args, args, "") or not match_params(expect.results, results, "") {
        let mutable expect_fmt = id.name + "(" + argjoin(expect.args) + ")"
        if expect.results.length() == 1 {
            expect_fmt += " " + argjoin(expect.results)
        } else if expect.results.length() > 1 {
            expect_fmt += " (" + argjoin(expect.results) + ")"
        }
        let mutable actual = type_string(sign)
        actual = strings::trim_prefix(actual, "func")
        actual = id.name + actual
        pass.report_rangef(id, "method %s should have signature %s", actual, expect_fmt)
    }
}

function type_string(typ: types::Type) -> string {
    return types::type_string(typ, (&types::Package)::name)
}

function argjoin(x: [string]) -> string {
    let mutable y = ([string])::with_length(x.length())
    for (i, s) in x {
        if s[0] == '=' {
            s = s[1..]
        }
        y[i] = s
    }
    return strings::join(y, ", ")
}

// Does each type in expect with the given prefix match the corresponding type in actual?
function match_params(expect: [string], mutable actual: &types::Tuple, prefix: string) -> boolean {
    for (i, x) in expect {
        if not strings::has_prefix(x, prefix) {
            continue
        }
        if i >= actual.len() {
            return false
        }
        if not match_param_type(x, actual.at(i).type()) {
            return false
        }
    }
    if prefix == "" and actual.len() > expect.length() {
        return false
    }
    return true
}

// Does this one type match?
function match_param_type(mutable expect: string, actual: types::Type) -> boolean {
    expect = strings::trim_prefix(expect, "=")
    let t = type_string(actual)
    return t == expect or ((t == "any" or t == "interface{}") and (expect == "any" or expect == "interface{}"))
}

let error_type = assert_as<&types::Interface>(types::universe.lookup("error").type().underlying())

function implements_error(actual: types::Type) -> boolean {
    return types::implements(actual, error_type)
}
