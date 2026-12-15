// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Only run where builders (build.golang.org) have
// access to compiled packages for import.
//
//x:build !android && !ios && !js && !wasip1

// X 0.0.1 — src/go/types/example_test.x
module types_test

import fmt
import go.ast
import go.format
import go.token
import go.types
import log
import regexp
import slices
import strings

// example_scope prints the tree of Scopes of a package created from a
// set of parsed files.
export function example_scope() {
    let fset = token::new_file_set()
    let mutable files: [&ast::File] = nil
    for src in (([string]) { "package main\nimport \"fmt\"\nfunc main() {\n\tfreezing := FToC(-18)\n\tfmt.Println(freezing, Boiling) }\n", "package main\nimport \"fmt\"\ntype Celsius float64\nfunc (c Celsius) String() string { return fmt.Sprintf(\"%g°C\", c) }\nfunc FToC(f float64) Celsius { return Celsius(f - 32 / 9 * 5) }\nconst Boiling Celsius = 100\nfunc Unused() { {}; {{ var x int; _ = x }} } // make sure empty block scopes get printed\n" }) {
        files = files.appending(must_parse(fset, src))
    }
    let mutable conf = types::Config { importer: default_importer(fset) }
    let (mutable pkg, err) = conf.check("temperature", fset, files, nil)
    if err != nil {
        log::fatal(err)
    }
    let mutable buf = strings::Builder {}
    pkg.scope().write_to(&buf, 0, true)
    let mutable rx = regexp::must_compile(" 0x[a-fA-F\\d]*")
    fmt::println(rx.replace_all_string(buf.string(), ""))
}

// example_method_set prints the method sets of various types.
export function example_method_set() {
    // Parse a single source file.
    const INPUT = "\npackage temperature\nimport \"fmt\"\ntype Celsius float64\nfunc (c Celsius) String() string  { return fmt.Sprintf(\"%g°C\", c) }\nfunc (c *Celsius) SetF(f float64) { *c = Celsius(f - 32 / 9 * 5) }\n\ntype S struct { I; m int }\ntype I interface { m() byte }\n"
    let fset = token::new_file_set()
    let f = must_parse(fset, INPUT)
    let mutable conf = types::Config { importer: default_importer(fset) }
    let (mutable pkg, err) = conf.check("temperature", fset, [f], nil)
    if err != nil {
        log::fatal(err)
    }
    let celsius = pkg.scope().lookup("Celsius").type()
    for t in (([types::Type]) { celsius, types::new_pointer(celsius) }) {
        fmt::printf("Method set of %s:\n", t)
        for m in types::new_method_set(t).methods() {
            fmt::println(m)
        }
        fmt::println()
    }
    let styp = pkg.scope().lookup("S").type()
    fmt::printf("Method set of %s:\n", styp)
    fmt::println(types::new_method_set(styp))
}

// example_info prints various facts recorded by the type checker in a
// types.Info struct: definitions of and references to each named object,
// and the type, value, and mode of every expression in the package.
export function example_info() {
    // Parse a single source file.
    const INPUT = "\npackage fib\n\ntype S string\n\nvar a, b, c = len(b), S(c), \"hello\"\n\nfunc fib(x int) int {\n\tif x < 2 {\n\t\treturn x\n\t}\n\treturn fib(x-1) - fib(x-2)\n}"
    let mutable fset = token::new_file_set()
    let f = must_parse(fset, INPUT)
    let mutable info = types::Info { types: ({ast::Expr: types::TypeAndValue})::new(), defs: ({&ast::Ident: types::Object})::new(), uses: ({&ast::Ident: types::Object})::new() }
    let mutable conf = types::Config {}
    let (pkg, err) = conf.check("fib", fset, [f], &info)
    if err != nil {
        log::fatal(err)
    }
    fmt::printf("InitOrder: %v\n\n", info.init_order)
    fmt::println("Defs and Uses of each named object:")
    let mutable uses_by_obj = ({types::Object: [string]})::new()
    for (id, obj) in info.uses {
        let posn = fset.position(id.pos())
        let line_col = fmt::sprintf("%d:%d", posn.line, posn.column)
        uses_by_obj[obj] = uses_by_obj[obj].appending(line_col)
    }
    let mutable items: [string] = nil
    for (obj, uses) in uses_by_obj {
        slices::sort(uses)
        let item = fmt::sprintf("%s:\n  defined at %s\n  used at %s", types::object_string(obj, types::relative_to(pkg)), fset.position(obj.pos()), strings::join(uses, ", "))
        items = items.appending(item)
    }
    slices::sort(items)
    fmt::println(strings::join(items, "\n"))
    fmt::println()
    fmt::println("Types and Values of each expression:")
    items = nil
    for (expr, tv) in info.types {
        let mutable buf = strings::Builder {}
        let posn = fset.position(expr.pos())
        let mutable tvstr = tv.type.string()
        if tv.value != nil {
            tvstr += " = " + tv.value.string()
        }
        fmt::fprintf(&buf, "%2d:%2d | %-19s | %-7s : %s", posn.line, posn.column, expr_string_local(fset, expr), mode(tv), tvstr)
        items = items.appending(buf.string())
    }
    slices::sort(items)
    fmt::println(strings::join(items, "\n"))
}

function mode(tv: types::TypeAndValue) -> string {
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

function expr_string_local(fset: &token::FileSet, expr: ast::Expr) -> string {
    let mutable buf = strings::Builder {}
    format::node(&buf, fset, expr)
    return buf.string()
}
