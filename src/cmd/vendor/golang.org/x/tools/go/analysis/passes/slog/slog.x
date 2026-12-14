// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// TODO(jba) deduce which functions wrap the log/slog functions, and use the
// fact mechanism to propagate this information, so we can provide diagnostics
// for user-supplied wrappers.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/go/analysis/passes/slog/slog.go
module slog

import embed as _
import fmt
import go.ast
import go.token
import go.types
import "golang.org/x/tools/go/analysis"
import "golang.org/x/tools/go/analysis/passes/inspect"
import "golang.org/x/tools/go/ast/inspector"
import "golang.org/x/tools/go/types/typeutil"
import "golang.org/x/tools/internal/analysis/analyzerutil"
import "golang.org/x/tools/internal/astutil"
import "golang.org/x/tools/internal/typesinternal"

//go:embed doc.go
let mutable doc: string = ""

export let analyzer = &analysis::Analyzer {
    name: "slog",
    doc: analyzerutil::must_extract_doc(doc, "slog"),
    url: "https://pkg.go.dev/golang.org/x/tools/go/analysis/passes/slog",
    requires: [inspect::analyzer],
    run: run,
}

let string_type = types::universe.lookup("string").type()

// A position describes what is expected to appear in an argument position.
type Position = integer

// KEY is an argument position that should hold a string key or an Attr.
const KEY: Position = 0

// VALUE is an argument position that should hold a value.
const VALUE: Position = 1

// UNKNOWN represents that we do not know if position should hold a key or a value.
const UNKNOWN: Position = 2

function run(mutable pass: &analysis::Pass) -> (any, Error) {
    let mutable attr_type: types::Type = nil
    let mutable inspect = assert_as<&inspector::Inspector>(pass.result_of[inspect::analyzer])
    let node_filter: [ast::Node] = [nil as &ast::CallExpr]
    inspect.preorder(node_filter, function(node: ast::Node) {
        let call = assert_as<&ast::CallExpr>(node)
        let mutable fn = typeutil::static_callee(pass.types_info, call)
        if fn == nil {
            return
        }
        if call.ellipsis != token::NO_POS {
            return
        }
        let (mutable skip_args, ok) = kv_func_skip_args(fn)
        if not ok {
            return
        }
        if attr_type == nil {
            attr_type = fn.pkg().scope().lookup("Attr").type()
        }
        if is_method_expr(pass.types_info, call) {
            skip_args += 1
        }
        if call.args.length() <= skip_args {
            return
        }
        let mutable pos = KEY
        let mutable unknown_arg: ast::Expr = nil
        for arg in call.args[skip_args..] {
            let t = pass.types_info.types[arg].type
            when pos is {
                KEY => {
                    when {
                        t == string_type => {
                            pos = VALUE
                        }
                        is_attr(t) => {
                            pos = KEY
                        }
                        types::is_interface(t) => {
                            if types::assignable_to(string_type, t) {
                                pos = UNKNOWN
                                continue
                            } else if attr_type != nil and types::assignable_to(attr_type, t) {
                                pos = KEY
                                continue
                            }
                            {
                                if unknown_arg == nil {
                                    pass.report_rangef(arg, "%s arg %q should be a string or a slog.Attr (possible missing key or value)", short_name(fn), astutil::format(pass.fset, arg))
                                } else {
                                    pass.report_rangef(arg, "%s arg %q should probably be a string or a slog.Attr (previous arg %q cannot be a key)", short_name(fn), astutil::format(pass.fset, arg), astutil::format(pass.fset, unknown_arg))
                                }
                                return
                            }
                        }
                        _ => {
                            if unknown_arg == nil {
                                pass.report_rangef(arg, "%s arg %q should be a string or a slog.Attr (possible missing key or value)", short_name(fn), astutil::format(pass.fset, arg))
                            } else {
                                pass.report_rangef(arg, "%s arg %q should probably be a string or a slog.Attr (previous arg %q cannot be a key)", short_name(fn), astutil::format(pass.fset, arg), astutil::format(pass.fset, unknown_arg))
                            }
                            return
                        }
                    }
                }
                VALUE => {
                    pos = KEY
                }
                UNKNOWN => {
                    unknown_arg = arg
                    if t != string_type and not is_attr(t) and not types::is_interface(t) {
                        pos = KEY
                    }
                }
            }
        }
        if pos == VALUE {
            if unknown_arg == nil {
                pass.report_rangef(call, "call to %s missing a final value", short_name(fn))
            } else {
                pass.report_rangef(call, "call to %s has a missing or misplaced value", short_name(fn))
            }
        }
    })
    return (nil, nil)
}

function is_attr(t: types::Type) -> boolean {
    return typesinternal::is_type_named(t, "log/slog", "Attr")
}

// short_name returns a name for the function that is shorter than FullName.
// Examples:
// "slog.Info" (instead of "log/slog.Info")
// "slog.Logger.With" (instead of "(*log/slog.Logger).With")
function short_name(mutable fn: &types::Func) -> string {
    let mutable r: string = ""
    {
        let mutable recv = fn.signature().recv()
        if recv != nil {
            {
                let (_, mutable named) = typesinternal::receiver_named(recv)
                if named != nil {
                    r = named.obj().object.name()
                } else {
                    r = recv.object.type().string()
                }
            }
            r += "."
        }
    }
    return fmt::sprintf("%s.%s%s", fn.pkg().name(), r, fn.object.name())
}

// If fn is a slog function that has a ...any parameter for key-value pairs,
// kvFuncSkipArgs returns the number of arguments to skip over to reach the
// corresponding arguments, and true.
// Otherwise it returns (0, false).
function kv_func_skip_args(mutable fn: &types::Func) -> (integer, boolean) {
    {
        let mutable pkg = fn.pkg()
        if pkg == nil or pkg.path() != "log/slog" {
            return (0, false)
        }
    }
    let mutable recv_name: string = ""
    {
        let recv = fn.signature().recv()
        if recv != nil {
            let (_, mutable named) = typesinternal::receiver_named(recv)
            if named == nil {
                return (0, false)
            }
            recv_name = named.obj().object.name()
        }
    }
    let (skip, ok) = kv_funcs[recv_name][fn.object.name()]
    return (skip, ok)
}

// The names of functions and methods in log/slog that take
// ...any for key-value pairs, mapped to the number of initial args to skip in
// order to get to the ones that match the ...any parameter.
// The first key is the dereferenced receiver type name, or "" for a function.
let kv_funcs = {
    "": {
        "Debug": 1,
        "Info": 1,
        "Warn": 1,
        "Error": 1,
        "DebugContext": 2,
        "InfoContext": 2,
        "WarnContext": 2,
        "ErrorContext": 2,
        "Log": 3,
        "Group": 1,
    },
    "Logger": {
        "Debug": 1,
        "Info": 1,
        "Warn": 1,
        "Error": 1,
        "DebugContext": 2,
        "InfoContext": 2,
        "WarnContext": 2,
        "ErrorContext": 2,
        "Log": 3,
        "With": 0,
    },
    "Record": { "Add": 0 },
}

// is_method_expr reports whether a call is to a MethodExpr.
function is_method_expr(info: &types::Info, c: &ast::CallExpr) -> boolean {
    let (s, ok) = try_as<&ast::SelectorExpr>(c.fun)
    if not ok {
        return false
    }
    let mutable sel = info.selections[s]
    return sel != nil and sel.kind() == types::METHOD_EXPR
}
