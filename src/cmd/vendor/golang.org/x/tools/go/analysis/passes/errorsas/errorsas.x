// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package errorsas defines an Analyzer that checks that the second argument to
// [errors.As] is a pointer to a type implementing error.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/go/analysis/passes/errorsas/errorsas.go
module errorsas

import errors
import go.ast
import go.types
import "golang.org/x/tools/go/analysis"
import "golang.org/x/tools/internal/analysis/typeindex" as typeindexanalyzer
import "golang.org/x/tools/internal/typesinternal/typeindex"

export const DOC = "report passing non-pointer or non-error values to errors.As\n\nThe errorsas analyzer reports calls to errors.As where the type\nof the second argument is not a pointer to a type implementing error.\nFor example:\n\n\tvar unwrappedErr net.DNSError\n\terrors.As(err, unwrappedErr) // should use &unwrappedErr, DNSError.Error has a pointer receiver\n"

export let analyzer = &analysis::Analyzer {
    name: "errorsas",
    doc: DOC,
    url: "https://pkg.go.dev/golang.org/x/tools/go/analysis/passes/errorsas",
    requires: [typeindexanalyzer::analyzer],
    run: run,
}

function run(mutable pass: &analysis::Pass) -> (any, Error) {
    when pass.pkg.path() is {
        "errors" | "errors_test" => {
            return (nil, nil)
        }
    }
    let mutable index = assert_as<&typeindex::Index>(pass.result_of[typeindexanalyzer::analyzer])
    let info = pass.types_info
    for cur_call in index.calls(index.object("errors", "As")) {
        let call = assert_as<&ast::CallExpr>(cur_call.node())
        if call.args.length() < 2 {
            continue
        }
        {
            let err = check_as_target(info, call.args[1])
            if err != nil {
                pass.report_rangef(call, "%v", err)
                continue
            }
        }
    }
    return (nil, nil)
}

// check_as_target reports an error if the second argument to errors.As is invalid.
function check_as_target(info: &types::Info, e: ast::Expr) -> Error {
    let t = info.types[e].type
    if types::identical(t.underlying(), any_type) {
        return nil
    }
    let (mutable pt, ok) = try_as<&types::Pointer>(t.underlying())
    if not ok {
        return errors::new("second argument to errors.As must be a non-nil pointer to either a type that implements error, or to any interface type")
    }
    if types::identical(pt.elem(), error_type) {
        return errors::new("second argument to errors.As should not be *error")
    }
    if not types::is_interface(pt.elem()) and not types::assignable_to(pt.elem(), error_type) {
        return errors::new("second argument to errors.As must be a non-nil pointer to either a type that implements error, or to any interface type")
    }
    return nil
}

let any_type = types::universe.lookup("any").type()

let error_type = types::universe.lookup("error").type()
