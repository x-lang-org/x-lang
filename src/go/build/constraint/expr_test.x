// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/go/build/constraint/expr_test.go
module constraint

import fmt
import maps
import reflect
import slices
import strings
import testing

let expr_string_tests: [struct { x: Expr, out: string }] = [
    struct { x: Expr, out: string } { x: tag("abc"), out: "abc" },
    struct { x: Expr, out: string } { x: negate(tag("abc")), out: "!abc" },
    struct { x: Expr, out: string } { x: negate(and_also(tag("abc"), tag("def"))), out: "!(abc && def)" },
    struct { x: Expr, out: string } { x: and_also(tag("abc"), or_else(tag("def"), tag("ghi"))), out: "abc && (def || ghi)" },
    struct { x: Expr, out: string } { x: or_else(and_also(tag("abc"), tag("def")), tag("ghi")), out: "(abc && def) || ghi" }
]

export function test_expr_string(mutable t: &testing::T) {
    for (i, tt) in expr_string_tests {
        t.run(fmt::sprint(i), function(mutable t: &testing::T) {
            let s = tt.x.string()
            if s != tt.out {
                t.common.errorf("String() mismatch:\nhave %s\nwant %s", s, tt.out)
            }
        })
    }
}

let lex_tests: [struct { in: string, out: string }] = [
    struct { in: string, out: string } { in: "", out: "" },
    struct { in: string, out: string } { in: "x", out: "x" },
    struct { in: string, out: string } { in: "x.y", out: "x.y" },
    struct { in: string, out: string } { in: "x_y", out: "x_y" },
    struct { in: string, out: string } { in: "αx", out: "αx" },
    struct { in: string, out: string } { in: "αx²", out: "αx err: invalid syntax at ²" },
    struct { in: string, out: string } { in: "go1.2", out: "go1.2" },
    struct { in: string, out: string } { in: "x y", out: "x y" },
    struct { in: string, out: string } { in: "x!y", out: "x ! y" },
    struct { in: string, out: string } { in: "&&||!()xy yx ", out: "&& || ! ( ) xy yx" },
    struct { in: string, out: string } { in: "x~", out: "x err: invalid syntax at ~" },
    struct { in: string, out: string } { in: "x ~", out: "x err: invalid syntax at ~" },
    struct { in: string, out: string } { in: "x &", out: "x err: invalid syntax at &" },
    struct { in: string, out: string } { in: "x &y", out: "x err: invalid syntax at &" }
]

export function test_lex(mutable t: &testing::T) {
    for (i, tt) in lex_tests {
        t.run(fmt::sprint(i), function(mutable t: &testing::T) {
            let p = &ExprParser { s: tt.in }
            let mutable out = ""
            loop {
                let (tok, err) = lex_help(p)
                if tok == "" and err == nil {
                    break
                }
                if out != "" {
                    out += " "
                }
                if err != nil {
                    out += "err: " + err.error()
                    break
                }
                out += tok
            }
            if out != tt.out {
                t.common.errorf("lex(%q):\nhave %s\nwant %s", tt.in, out, tt.out)
            }
        })
    }
}

function lex_help(mutable p: &ExprParser) -> (string, Error) {
    let mutable err: Error = nil
    defer function() {
        {
            let e = recover()
            if e != nil {
                {
                    let (e, ok) = try_as<&SyntaxError>(e)
                    if ok {
                        err = e
                        return
                    }
                }
                panic(e)
            }
        }
    }()
    p.lex()
    return (p.tok, nil)
}

let parse_expr_tests: [struct { in: string, x: Expr }] = [
    struct { in: string, x: Expr } { in: "x", x: tag("x") },
    struct { in: string, x: Expr } { in: "x&&y", x: and_also(tag("x"), tag("y")) },
    struct { in: string, x: Expr } { in: "x||y", x: or_else(tag("x"), tag("y")) },
    struct { in: string, x: Expr } { in: "(x)", x: tag("x") },
    struct { in: string, x: Expr } { in: "x||y&&z", x: or_else(tag("x"), and_also(tag("y"), tag("z"))) },
    struct { in: string, x: Expr } { in: "x&&y||z", x: or_else(and_also(tag("x"), tag("y")), tag("z")) },
    struct { in: string, x: Expr } { in: "x&&(y||z)", x: and_also(tag("x"), or_else(tag("y"), tag("z"))) },
    struct { in: string, x: Expr } { in: "(x||y)&&z", x: and_also(or_else(tag("x"), tag("y")), tag("z")) },
    struct { in: string, x: Expr } { in: "!(x&&y)", x: negate(and_also(tag("x"), tag("y"))) }
]

export function test_parse_expr(mutable t: &testing::T) {
    for (i, tt) in parse_expr_tests {
        t.run(fmt::sprint(i), function(mutable t: &testing::T) {
            let (x, err) = parse_expr(tt.in)
            if err != nil {
                t.common.fatal(err)
            }
            if x.string() != tt.x.string() {
                t.common.errorf("parseExpr(%q):\nhave %s\nwant %s", tt.in, x, tt.x)
            }
        })
    }
}

let parse_expr_error_tests: [struct { in: string, err: Error }] = [
    struct { in: string, err: Error } { in: "x && ", err: &SyntaxError { offset: 5, err: "unexpected end of expression" } },
    struct { in: string, err: Error } { in: "x && (", err: &SyntaxError { offset: 6, err: "missing close paren" } },
    struct { in: string, err: Error } { in: "x && ||", err: &SyntaxError { offset: 5, err: "unexpected token ||" } },
    struct { in: string, err: Error } { in: "x && !", err: &SyntaxError { offset: 6, err: "unexpected end of expression" } },
    struct { in: string, err: Error } { in: "x && !!", err: &SyntaxError { offset: 6, err: "double negation not allowed" } },
    struct { in: string, err: Error } { in: "x !", err: &SyntaxError { offset: 2, err: "unexpected token !" } },
    struct { in: string, err: Error } { in: "x && (y", err: &SyntaxError { offset: 5, err: "missing close paren" } }
]

export function test_parse_error(mutable t: &testing::T) {
    for (i, tt) in parse_expr_error_tests {
        t.run(fmt::sprint(i), function(mutable t: &testing::T) {
            let (x, err) = parse_expr(tt.in)
            if err == nil {
                t.common.fatalf("parseExpr(%q) = %v, want error", tt.in, x)
            }
            if not reflect::deep_equal(err, tt.err) {
                t.common.fatalf("parseExpr(%q): wrong error:\nhave %#v\nwant %#v", tt.in, err, tt.err)
            }
        })
    }
}

let expr_eval_tests: [struct { in: string, ok: boolean, tags: string }] = [
    struct { in: string, ok: boolean, tags: string } { in: "x", ok: false, tags: "x" },
    struct { in: string, ok: boolean, tags: string } { in: "x && y", ok: false, tags: "x y" },
    struct { in: string, ok: boolean, tags: string } { in: "x || y", ok: false, tags: "x y" },
    struct { in: string, ok: boolean, tags: string } { in: "!x && yes", ok: true, tags: "x yes" },
    struct { in: string, ok: boolean, tags: string } { in: "yes || y", ok: true, tags: "y yes" }
]

export function test_expr_eval(mutable t: &testing::T) {
    for (i, tt) in expr_eval_tests {
        t.run(fmt::sprint(i), function(mutable t: &testing::T) {
            let (x, err) = parse_expr(tt.in)
            if err != nil {
                t.common.fatal(err)
            }
            let mutable tags = ({string: boolean})::new()
            let mutable want_tags = ({string: boolean})::new()
            for tag in strings::fields(tt.tags) {
                want_tags[tag] = true
            }
            let has_tag = function(tag: string) -> boolean {
                tags[tag] = true
                return tag == "yes"
            }
            let ok = x.eval(has_tag)
            if ok != tt.ok or not maps::equal(tags, want_tags) {
                t.common.errorf("Eval(%#q):\nhave ok=%v, tags=%v\nwant ok=%v, tags=%v", tt.in, ok, tags, tt.ok, want_tags)
            }
        })
    }
}

let parse_plus_build_expr_tests: [struct { in: string, x: Expr }] = [
    struct { in: string, x: Expr } { in: "x", x: tag("x") },
    struct { in: string, x: Expr } { in: "x,y", x: and_also(tag("x"), tag("y")) },
    struct { in: string, x: Expr } { in: "x y", x: or_else(tag("x"), tag("y")) },
    struct { in: string, x: Expr } { in: "x y,z", x: or_else(tag("x"), and_also(tag("y"), tag("z"))) },
    struct { in: string, x: Expr } { in: "x,y z", x: or_else(and_also(tag("x"), tag("y")), tag("z")) },
    struct { in: string, x: Expr } { in: "x,!y !z", x: or_else(and_also(tag("x"), negate(tag("y"))), negate(tag("z"))) },
    struct { in: string, x: Expr } { in: "!! x", x: or_else(tag("ignore"), tag("x")) },
    struct { in: string, x: Expr } { in: "!!x", x: tag("ignore") },
    struct { in: string, x: Expr } { in: "!x", x: negate(tag("x")) },
    struct { in: string, x: Expr } { in: "!", x: tag("ignore") },
    struct { in: string, x: Expr } { in: "", x: tag("ignore") }
]

export function test_parse_plus_build_expr(mutable t: &testing::T) {
    for (i, tt) in parse_plus_build_expr_tests {
        t.run(fmt::sprint(i), function(mutable t: &testing::T) {
            let (x, _) = parse_plus_build_expr(tt.in)
            if x.string() != tt.x.string() {
                t.common.errorf("parsePlusBuildExpr(%q):\nhave %v\nwant %v", tt.in, x, tt.x)
            }
        })
    }
}

let constraint_tests: [struct { in: string, x: Expr, err: string }] = [
    struct { in: string, x: Expr, err: string } { in: "//+build !", x: tag("ignore"), err: "" },
    struct { in: string, x: Expr, err: string } { in: "//+build", x: tag("ignore"), err: "" },
    struct { in: string, x: Expr, err: string } { in: "//+build x y", x: or_else(tag("x"), tag("y")), err: "" },
    struct { in: string, x: Expr, err: string } { in: "// +build x y \n", x: or_else(tag("x"), tag("y")), err: "" },
    struct { in: string, x: Expr, err: string } { in: "// +build x y \n ", x: nil, err: "not a build constraint" },
    struct { in: string, x: Expr, err: string } { in: "// +build x y \nmore", x: nil, err: "not a build constraint" },
    struct { in: string, x: Expr, err: string } { in: " //+build x y", x: nil, err: "not a build constraint" },
    struct { in: string, x: Expr, err: string } { in: "//go:build x && y", x: and_also(tag("x"), tag("y")), err: "" },
    struct { in: string, x: Expr, err: string } { in: "//go:build x && y\n", x: and_also(tag("x"), tag("y")), err: "" },
    struct { in: string, x: Expr, err: string } { in: "//go:build x && y\n ", x: nil, err: "not a build constraint" },
    struct { in: string, x: Expr, err: string } { in: "//go:build x && y\nmore", x: nil, err: "not a build constraint" },
    struct { in: string, x: Expr, err: string } { in: " //go:build x && y", x: nil, err: "not a build constraint" },
    struct { in: string, x: Expr, err: string } { in: "//go:build\n", x: nil, err: "unexpected end of expression" }
]

export function test_parse(mutable t: &testing::T) {
    for (i, tt) in constraint_tests {
        t.run(fmt::sprint(i), function(mutable t: &testing::T) {
            let (x, err) = parse(tt.in)
            if err != nil {
                if tt.err == "" {
                    t.common.errorf("Constraint(%q): unexpected error: %v", tt.in, err)
                } else if not strings::contains(err.error(), tt.err) {
                    t.common.errorf("Constraint(%q): error %v, want %v", tt.in, err, tt.err)
                }
                return
            }
            if tt.err != "" {
                t.common.errorf("Constraint(%q) = %v, want error %v", tt.in, x, tt.err)
                return
            }
            if x.string() != tt.x.string() {
                t.common.errorf("Constraint(%q):\nhave %v\nwant %v", tt.in, x, tt.x)
            }
        })
    }
}

let plus_build_lines_tests: [struct { in: string, out: [string], err: Error }] = [
    struct { in: string, out: [string], err: Error } { in: "x", out: ["x"], err: nil },
    struct { in: string, out: [string], err: Error } { in: "x && !y", out: ["x,!y"], err: nil },
    struct { in: string, out: [string], err: Error } { in: "x || y", out: ["x y"], err: nil },
    struct { in: string, out: [string], err: Error } { in: "x && (y || z)", out: ["x", "y z"], err: nil },
    struct { in: string, out: [string], err: Error } { in: "!(x && y)", out: ["!x !y"], err: nil },
    struct { in: string, out: [string], err: Error } { in: "x || (y && z)", out: ["x y,z"], err: nil },
    struct { in: string, out: [string], err: Error } { in: "w && (x || (y && z))", out: ["w", "x y,z"], err: nil },
    struct { in: string, out: [string], err: Error } { in: "v || (w && (x || (y && z)))", out: nil, err: err_complex }
]

export function test_plus_build_lines(mutable t: &testing::T) {
    for (i, tt) in plus_build_lines_tests {
        t.run(fmt::sprint(i), function(mutable t: &testing::T) {
            let (x, mutable err) = parse_expr(tt.in)
            if err != nil {
                t.common.fatal(err)
            }
            let mutable lines: [string] = nil
            (lines, err) = plus_build_lines(x)
            if err != nil {
                if tt.err == nil {
                    t.common.errorf("PlusBuildLines(%q): unexpected error: %v", tt.in, err)
                } else if tt.err != err {
                    t.common.errorf("PlusBuildLines(%q): error %v, want %v", tt.in, err, tt.err)
                }
                return
            }
            if tt.err != nil {
                t.common.errorf("PlusBuildLines(%q) = %v, want error %v", tt.in, lines, tt.err)
                return
            }
            let mutable want: [string] = nil
            for line in tt.out {
                want = want.appending("// +build " + line)
            }
            if not slices::equal(lines, want) {
                t.common.errorf("PlusBuildLines(%q):\nhave %q\nwant %q", tt.in, lines, want)
            }
        })
    }
}

export function test_size_limits(mutable t: &testing::T) {
    for tc in [struct { name: string, expr: string } { name: "go:build or limit", expr: "//go:build " + strings::repeat("a || ", MAX_SIZE + 2) }, struct { name: string, expr: string } { name: "go:build and limit", expr: "//go:build " + strings::repeat("a && ", MAX_SIZE + 2) }, struct { name: string, expr: string } { name: "go:build and depth limit", expr: "//go:build " + strings::repeat("(a &&", MAX_SIZE + 2) }, struct { name: string, expr: string } { name: "go:build or depth limit", expr: "//go:build " + strings::repeat("(a ||", MAX_SIZE + 2) }] {
        t.run(tc.name, function(mutable t: &testing::T) {
            let (_, err) = parse(tc.expr)
            if err == nil {
                t.common.error("expression did not trigger limit")
            } else {
                {
                    let (syntax_err, ok) = try_as<&SyntaxError>(err)
                    if not ok or syntax_err.err != "build expression too large" {
                        if not ok {
                            t.common.errorf("unexpected error: %v", err)
                        } else {
                            t.common.errorf("unexpected syntax error: %s", syntax_err.err)
                        }
                    }
                }
            }
        })
    }
}

export function test_plus_size_limits(mutable t: &testing::T) {
    let max_old_size = 100
    for tc in [struct { name: string, expr: string } { name: "+build or limit", expr: "// +build " + strings::repeat("a ", max_old_size + 2) }, struct { name: string, expr: string } { name: "+build and limit", expr: "// +build " + strings::repeat("a,", max_old_size + 2) }] {
        t.run(tc.name, function(mutable t: &testing::T) {
            let (_, err) = parse(tc.expr)
            if err == nil {
                t.common.error("expression did not trigger limit")
            } else if err != err_complex {
                t.common.errorf("unexpected error: got %q, want %q", err, err_complex)
            }
        })
    }
}
