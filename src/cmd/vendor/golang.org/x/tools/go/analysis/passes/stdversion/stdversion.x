// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package stdversion reports uses of standard library symbols that are
// "too new" for the Go version in force in the referring file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/go/analysis/passes/stdversion/stdversion.go
module stdversion

import go.ast
import go.build
import go.types
import slices
import "golang.org/x/tools/go/analysis"
import "golang.org/x/tools/go/analysis/passes/inspect"
import "golang.org/x/tools/go/ast/inspector"
import "golang.org/x/tools/internal/stdlib"
import "golang.org/x/tools/internal/typesinternal"
import "golang.org/x/tools/internal/versions"

export const DOC = "report uses of too-new standard library symbols\n\nThe stdversion analyzer reports references to symbols in the standard\nlibrary that were introduced by a Go release higher than the one in\nforce in the referring file. (Recall that the file's Go version is\ndefined by the 'go' directive its module's go.mod file, or by a\n\"//go:build go1.X\" build tag at the top of the file.)\n\nThe analyzer does not report a diagnostic for a reference to a \"too\nnew\" field or method of a type that is itself \"too new\", as this may\nhave false positives, for example if fields or methods are accessed\nthrough a type alias that is guarded by a Go version constraint.\n"

export let analyzer = &analysis::Analyzer {
    name: "stdversion",
    doc: DOC,
    requires: [inspect::analyzer],
    url: "https://pkg.go.dev/golang.org/x/tools/go/analysis/passes/stdversion",
    run_despite_errors: true,
    run: run,
}

function run(mutable pass: &analysis::Pass) -> (any, Error) {
    if not slices::contains(build::default.release_tags, "go1.22") {
        return (nil, nil)
    }
    let pkg_version = pass.pkg.go_version()
    if not versions::at_least(pkg_version, "go1.21") {
        return (nil, nil)
    }
    // disallowedSymbols returns the set of standard library symbols
    // in a given package that are disallowed at the specified Go version.
    struct Key {
        pkg: &types::Package,
        version: string,
    }
    let mutable memo = ({Key: {types::Object: stdlib::Symbol}})::new()
    let disallowed_symbols = function(pkg: &types::Package, version: string) -> {types::Object: stdlib::Symbol} {
        let k = Key { pkg: pkg, version: version }
        let (mutable disallowed, ok) = memo[k]
        if not ok {
            disallowed = typesinternal::too_new_std_symbols(pkg, version)
            memo[k] = disallowed
        }
        return disallowed
    }
    let mutable inspect = assert_as<&inspector::Inspector>(pass.result_of[inspect::analyzer])
    let node_filter: [ast::Node] = [nil as &ast::File, nil as &ast::Ident]
    let mutable file_version: string = ""
    inspect.preorder(node_filter, function(n: ast::Node) {
        when n is {
            &ast::File as n => {
                if ast::is_generated(n) {
                    file_version = ""
                } else {
                    file_version = versions::lang(versions::file_version(pass.types_info, n))
                }
            }
            &ast::Ident as n => {
                if file_version != "" {
                    {
                        let (obj, ok) = pass.types_info.uses[n]
                        if ok and obj.pkg() != nil {
                            let disallowed = disallowed_symbols(obj.pkg(), file_version)
                            {
                                let (sym, ok) = disallowed[origin(obj)]
                                if ok {
                                    pass.report_rangef(n, "%s.%s requires %v or later (%s is %s)", obj.pkg().name(), sym.name, sym.version, cond(file_version != pkg_version, "file", "module"), file_version)
                                }
                            }
                        }
                    }
                }
            }
        }
    })
    return (nil, nil)
}

// origin returns the original uninstantiated symbol for obj.
function origin(obj: types::Object) -> types::Object {
    when obj is {
        &types::Var as obj => {
            return obj.origin()
        }
        &types::Func as obj => {
            return obj.origin()
        }
        &types::TypeName as obj => {
            {
                let (mutable named, ok) = try_as<&types::Named>(obj.object.type())
                if ok {
                    return named.origin().obj()
                }
            }
        }
    }
    return obj
}

function cond<T>(cond: boolean, t: T, f: T) -> T {
    if cond {
        return t
    } else {
        return f
    }
}
