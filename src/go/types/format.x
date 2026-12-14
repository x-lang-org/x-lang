// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file implements (error and trace) message formatting support.

// Translated from go1.27.5 src/go/types/format.go
module types

import bytes
import fmt
import go.ast
import go.token
import strconv
import strings

function sprintf(mutable fset: &token::FileSet, qf: Qualifier, tp_subscripts: boolean, format: string, mutable args: [any]...) -> string {
    for (i, arg) in args {
        when arg is {
            nil => {
                arg = "<nil>"
            }
            Operand => {
                panic("got operand instead of *operand")
            }
            &Operand as a => {
                arg = operand_string(a, qf)
            }
            [&Operand] as a => {
                let mutable buf = strings::Builder {}
                buf.write_byte('[')
                for (i, x) in a {
                    if i > 0 {
                        buf.write_string(", ")
                    }
                    buf.write_string(operand_string(x, qf))
                }
                buf.write_byte(']')
                arg = buf.string()
            }
            token::Pos as a => {
                if fset != nil {
                    arg = fset.position(a).string()
                }
            }
            ast::Expr as a => {
                arg = expr_string(a)
            }
            [ast::Expr] as a => {
                let mutable buf = bytes::Buffer {}
                buf.write_byte('[')
                write_expr_list(&buf, a)
                buf.write_byte(']')
                arg = buf.string()
            }
            Object as a => {
                arg = object_string(a, qf)
            }
            Type as a => {
                let mutable buf = bytes::Buffer {}
                let mutable w = new_type_writer(&buf, qf)
                w.tp_subscripts = tp_subscripts
                w.typ(a)
                arg = buf.string()
            }
            [Type] as a => {
                let mutable buf = bytes::Buffer {}
                let mutable w = new_type_writer(&buf, qf)
                w.tp_subscripts = tp_subscripts
                buf.write_byte('[')
                for (i, x) in a {
                    if i > 0 {
                        buf.write_string(", ")
                    }
                    w.typ(x)
                }
                buf.write_byte(']')
                arg = buf.string()
            }
            [&TypeParam] as a => {
                let mutable buf = bytes::Buffer {}
                let mutable w = new_type_writer(&buf, qf)
                w.tp_subscripts = tp_subscripts
                buf.write_byte('[')
                for (i, x) in a {
                    if i > 0 {
                        buf.write_string(", ")
                    }
                    w.typ(x)
                }
                buf.write_byte(']')
                arg = buf.string()
            }
        }
        args[i] = arg
    }
    return fmt::sprintf(format, args...)
}

// check may be nil.
function (check: &Checker).sprintf(format: string, args: [any]...) -> string {
    let mutable fset: &token::FileSet = nil
    let mutable qf: Qualifier = nil
    if check != nil {
        fset = check.fset
        qf = check.qualifier
    }
    return sprintf(fset, qf, false, format, args...)
}

function (mutable check: &Checker).trace(pos: token::Pos, format: string, args: [any]...) {
    let pos1 = check.fset.position(pos)
    let w = ndigits(pos1.line) + ndigits(pos1.column)
    let pad = "     "[..<__x_max__(5 - w, 0)]
    fmt::printf("%s%s:  %s%s\n", pos1, pad, strings::repeat(".  ", check.indent), sprintf(check.fset, check.qualifier, true, format, args...))
}

// ndigits returns the number of decimal digits in x.
// For x < 10, the result is always 1.
// For x > 100, the result is always 3.
function ndigits(x: integer) -> integer {
    when {
        x < 10 => {
            return 1
        }
        x < 100 => {
            return 2
        }
        _ => {
            return 3
        }
    }
}

// Checker.dump is only needed for debugging
function (check: &Checker).dump(format: string, args: [any]...) {
    fmt::println(sprintf(check.fset, check.qualifier, true, format, args...))
}

function (mutable check: &Checker).qualifier(pkg: &Package) -> string {
    if pkg != check.pkg {
        if check.pkg_path_map == nil {
            check.pkg_path_map = ({string: {string: boolean}})::new()
            check.seen_pkg_map = ({&Package: boolean})::new()
            check.mark_imports(check.pkg)
        }
        if check.pkg_path_map[pkg.name_field].length() > 1 {
            return strconv::quote(pkg.path_field)
        }
        return pkg.name_field
    }
    return ""
}

// Checker.mark_imports recursively walks pkg and its imports, to record unique import
// paths in pkgPathMap.
function (mutable check: &Checker).mark_imports(pkg: &Package) {
    if check.seen_pkg_map[pkg] {
        return
    }
    check.seen_pkg_map[pkg] = true
    let (mutable for_name, ok) = check.pkg_path_map[pkg.name_field]
    if not ok {
        for_name = ({string: boolean})::new()
        check.pkg_path_map[pkg.name_field] = for_name
    }
    for_name[pkg.path_field] = true
    for imp in pkg.imports_field {
        check.mark_imports(imp)
    }
}

// strip_annotations removes internal (type) annotations from s.
function strip_annotations(s: string) -> string {
    let mutable buf = strings::Builder {}
    for r in s {
        if r < '₀' or '₀' + 10 <= r {
            buf.write_rune(r)
        }
    }
    if buf.len() < s.length() {
        return buf.string()
    }
    return s
}
