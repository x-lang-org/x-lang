// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Only run where builders (build.golang.org) have
// access to compiled packages for import.
//
//go:build !android && !ios && !js && !wasip1

// Translated from go1.27.5 src/cmd/compile/internal/types2/example_test.go
module types2_test

import cmd.compile.internal.syntax
import cmd.compile.internal.types2
import fmt
import log
import regexp
import slices
import strings

// example_scope prints the tree of Scopes of a package created from a
// set of parsed files.
export function example_scope() {
    let mutable files: [&syntax::File] = nil
    for src in ["package main\nimport \"fmt\"\nfunc main() {\n\tfreezing := FToC(-18)\n\tfmt.Println(freezing, Boiling) }\n", "package main\nimport \"fmt\"\ntype Celsius float64\nfunc (c Celsius) String() string { return fmt.Sprintf(\"%g°C\", c) }\nfunc FToC(f float64) Celsius { return Celsius(f - 32 / 9 * 5) }\nconst Boiling Celsius = 100\nfunc Unused() { {}; {{ var x int; _ = x }} } // make sure empty block scopes get printed\n"] {
        files = files.appending(must_parse(src))
    }
    let mutable conf = types2::Config { importer: default_importer() }
    let (mutable pkg, err) = conf.check("temperature", files, nil)
    if err != nil {
        log::fatal(err)
    }
    let mutable buf = strings::Builder {}
    pkg.scope().write_to(&buf, 0, true)
    let mutable rx = regexp::must_compile(" 0x[a-fA-F\\d]*")
    fmt::println(rx.replace_all_string(buf.string(), ""))
}

// example_info prints various facts recorded by the type checker in a
// types2.Info struct: definitions of and references to each named object,
// and the type, value, and mode of every expression in the package.
export function example_info() {
    // Parse a single source file.
    const INPUT = "\npackage fib\n\ntype S string\n\nvar a, b, c = len(b), S(c), \"hello\"\n\nfunc fib(x int) int {\n\tif x < 2 {\n\t\treturn x\n\t}\n\treturn fib(x-1) - fib(x-2)\n}"
    let mutable info = types2::Info { types: ({syntax::Expr: types2::TypeAndValue})::new(), defs: ({&syntax::Name: types2::Object})::new(), uses: ({&syntax::Name: types2::Object})::new() }
    let pkg = must_typecheck(INPUT, nil, &info)
    fmt::printf("InitOrder: %v\n\n", info.init_order)
    fmt::println("Defs and Uses of each named object:")
    let mutable uses_by_obj = ({types2::Object: [string]})::new()
    for (id, obj) in info.uses {
        let posn = id.expr.node.pos()
        let line_col = fmt::sprintf("%d:%d", posn.line(), posn.col())
        uses_by_obj[obj] = uses_by_obj[obj].appending(line_col)
    }
    let mutable items: [string] = nil
    for (obj, uses) in uses_by_obj {
        slices::sort(uses)
        let item = fmt::sprintf("%s:\n  defined at %s\n  used at %s", types2::object_string(obj, types2::relative_to(pkg)), obj.pos(), strings::join(uses, ", "))
        items = items.appending(item)
    }
    slices::sort(items)
    fmt::println(strings::join(items, "\n"))
    fmt::println()
    fmt::println("Types and Values of each expression:")
    items = nil
    for (expr, tv) in info.types {
        let mutable buf = strings::Builder {}
        let posn = syntax::start_pos(expr)
        let mutable tvstr = tv.type.string()
        if tv.value != nil {
            tvstr += " = " + tv.value.string()
        }
        fmt::fprintf(&buf, "%2d:%2d | %-19s | %-7s : %s", posn.line(), posn.col(), types2::expr_string(expr), mode(tv), tvstr)
        items = items.appending(buf.string())
    }
    slices::sort(items)
    fmt::println(strings::join(items, "\n"))
}

function mode(tv: types2::TypeAndValue) -> string {
    when {
        tv.is_void() => {
            return "void"
        }
        tv.is_type() => {
            return "type"
        }
        tv.is_builtin() => {
            return "builtin"
        }
        tv.is_nil() => {
            return "nil"
        }
        tv.assignable() => {
            if tv.addressable() {
                return "var"
            }
            return "mapindex"
        }
        tv.is_value() => {
            return "value"
        }
        _ => {
            return "unknown"
        }
    }
}
