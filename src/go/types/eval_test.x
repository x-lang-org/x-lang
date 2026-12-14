// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file contains tests for Eval.

// Translated from go1.27.5 src/go/types/eval_test.go
module types_test

import fmt
import go.ast
import go.parser
import go.token
import go.types
import internal.testenv
import strings
import testing
import go.types as .

function test_eval(mutable t: &testing::T, fset: &token::FileSet, pkg: &Package, pos: token::Pos, expr: string, typ: Type, typ_str: string, val_str: string) {
    let (got_tv, err) = eval(fset, pkg, pos, expr)
    if err != nil {
        t.common.errorf("Eval(%q) failed: %s", expr, err)
        return
    }
    if got_tv.type == nil {
        t.common.errorf("Eval(%q) got nil type but no error", expr)
        return
    }
    if typ != nil {
        if not identical(got_tv.type, typ) {
            t.common.errorf("Eval(%q) got type %s, want %s", expr, got_tv.type, typ)
            return
        }
    } else {
        let got_str = got_tv.type.string()
        if got_str != typ_str {
            t.common.errorf("Eval(%q) got type %s, want %s", expr, got_str, typ_str)
            return
        }
    }
    let mutable got_str = ""
    if got_tv.value != nil {
        got_str = got_tv.value.exact_string()
    }
    if got_str != val_str {
        t.common.errorf("Eval(%q) got value %s, want %s", expr, got_str, val_str)
    }
}

export function test_eval_basic(t: &testing::T) {
    let fset = token::new_file_set()
    for typ in typ[BOOL..<STRING + 1] {
        test_eval(t, fset, nil, nopos, typ.name(), typ, "", "")
    }
}

export function test_eval_composite(t: &testing::T) {
    let fset = token::new_file_set()
    for test in independent_test_types {
        test_eval(t, fset, nil, nopos, test.src, nil, test.str, "")
    }
}

export function test_eval_arith(t: &testing::T) {
    let tests = [
        "true", "false == false", "12345678 + 87654321 == 99999999", "10 * 20 == 200",
        "(1<<500)*2 >> 100 == 2<<400", "\"foo\" + \"bar\" == \"foobar\"", "\"abc\" <= \"bcd\"",
        "len([10]struct{}{}) == 2*5"
    ]
    let fset = token::new_file_set()
    for test in tests {
        test_eval(t, fset, nil, nopos, test, typ[UNTYPED_BOOL], "", "true")
    }
}

export function test_eval_pos(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    let sources = ["\n\t\tpackage p\n\t\timport \"fmt\"\n\t\timport m \"math\"\n\t\tconst c = 3.0\n\t\ttype T []int\n\t\tfunc f(a int, s string) float64 {\n\t\t\tfmt.Println(\"calling f\")\n\t\t\t_ = m.Pi // use package math\n\t\t\tconst d int = c + 1\n\t\t\tvar x int\n\t\t\tx = a + len(s)\n\t\t\treturn float64(x)\n\t\t\t/* true => true, untyped bool */\n\t\t\t/* fmt.Println => , func(a ...any) (n int, err error) */\n\t\t\t/* c => 3, untyped float */\n\t\t\t/* T => , p.T */\n\t\t\t/* a => , int */\n\t\t\t/* s => , string */\n\t\t\t/* d => 4, int */\n\t\t\t/* x => , int */\n\t\t\t/* d/c => 1, int */\n\t\t\t/* c/2 => 3/2, untyped float */\n\t\t\t/* m.Pi < m.E => false, untyped bool */\n\t\t}\n\t\t", "\n\t\tpackage p\n\t\t/* c => 3, untyped float */\n\t\ttype T1 /* T1 => , p.T1 */ struct {}\n\t\tvar v1 /* v1 => , int */ = 42\n\t\tfunc /* f1 => , func(v1 float64) */ f1(v1 float64) {\n\t\t\t/* f1 => , func(v1 float64) */\n\t\t\t/* v1 => , float64 */\n\t\t\tvar c /* c => 3, untyped float */ = \"foo\" /* c => , string */\n\t\t\t{\n\t\t\t\tvar c struct {\n\t\t\t\t\tc /* c => , string */ int\n\t\t\t\t}\n\t\t\t\t/* c => , struct{c int} */\n\t\t\t\t_ = c\n\t\t\t}\n\t\t\t_ = func(a, b, c int /* c => , string */) /* c => , int */ {\n\t\t\t\t/* c => , int */\n\t\t\t}\n\t\t\t_ = c\n\t\t\ttype FT /* FT => , p.FT */ interface{}\n\t\t}\n\t\t", "\n\t\tpackage p\n\t\t/* T => , p.T */\n\t\t", "\n\t\tpackage p\n\t\timport \"io\"\n\t\ttype R = io.Reader\n\t\tfunc _() {\n\t\t\t/* interface{R}.Read => , func(_ interface{io.Reader}, p []byte) (n int, err error) */\n\t\t\t_ = func() {\n\t\t\t\t/* interface{io.Writer}.Write => , func(_ interface{io.Writer}, p []byte) (n int, err error) */\n\t\t\t\ttype io interface {} // must not shadow io in line above\n\t\t\t}\n\t\t\ttype R interface {} // must not shadow R in first line of this function body\n\t\t}\n\t\t"]
    let fset = token::new_file_set()
    let mutable files: [&ast::File] = nil
    for (i, src) in sources {
        let (file, err) = parser::parse_file(fset, "p", src, parser::PARSE_COMMENTS | parser::SKIP_OBJECT_RESOLUTION)
        if err != nil {
            t.common.fatalf("could not parse file %d: %s", i, err)
        }
        if strings::contains(src, "interface{R}.Read") {
            continue
        }
        files = files.appending(file)
    }
    let mutable conf = Config { importer: default_importer(fset) }
    let (pkg, err) = conf.check("p", fset, files, nil)
    if err != nil {
        t.common.fatal(err)
    }
    for file in files {
        for group in file.comments {
            for comment in group.list {
                let s = comment.text
                if s.length() >= 4 and s[..<2] == "/*" and s[s.length() - 2..] == "*/" {
                    let (mutable str, typ) = split(s[2..<s.length() - 2], ", ")
                    let mutable val: string = ""
                    (str, val) = split(str, "=>")
                    test_eval(t, fset, pkg, comment.pos(), str, nil, typ, val)
                }
            }
        }
    }
}

// split splits string s at the first occurrence of s, trimming spaces.
function split(s: string, sep: string) -> (string, string) {
    let (before, after, _) = strings::cut(s, sep)
    return (strings::trim_space(before), strings::trim_space(after))
}

export function test_check_expr(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    // Each comment has the form /* expr => object */:
    // expr is an identifier or selector expression that is passed
    // to CheckExpr at the position of the comment, and object is
    // the string form of the object it denotes.
    const SRC = "\npackage p\n\nimport \"fmt\"\n\nconst c = 3.0\ntype T []int\ntype S struct{ X int }\n\nfunc f(a int, s string) S {\n\t/* fmt.Println => func fmt.Println(a ...any) (n int, err error) */\n\t/* fmt.Stringer.String => func (fmt.Stringer).String() string */\n\tfmt.Println(\"calling f\")\n\n\tvar fmt struct{ Println int }\n\t/* fmt => var fmt struct{Println int} */\n\t/* fmt.Println => field Println int */\n\t/* f(1, \"\").X => field X int */\n\tfmt.Println = 1\n\n\t/* append => builtin append */\n\n\t/* new(S).X => field X int */\n\n\treturn S{}\n}"
    let mutable fset = token::new_file_set()
    let f = must_parse(fset, SRC)
    let mutable conf = Config { importer: default_importer(fset) }
    let (pkg, err) = conf.check("p", fset, [f], nil)
    if err != nil {
        t.common.fatal(err)
    }
    let check_expr = function(pos: token::Pos, str: string) -> (Object, Error) {
        let (expr, err) = parser::parse_expr_from(fset, "eval", str, 0)
        if err != nil {
            return (nil, err)
        }
        let info = &Info { uses: ({&ast::Ident: Object})::new(), selections: ({&ast::SelectorExpr: &Selection})::new() }
        {
            let err = check_expr(fset, pkg, pos, expr, info)
            if err != nil {
                return (nil, fmt::errorf("CheckExpr(%q) failed: %s", str, err))
            }
        }
        when expr is {
            &ast::Ident as expr => {
                {
                    let (obj, ok) = info.uses[expr]
                    if ok {
                        return (obj, nil)
                    }
                }
            }
            &ast::SelectorExpr as expr => {
                {
                    let (mutable sel, ok) = info.selections[expr]
                    if ok {
                        return (sel.obj(), nil)
                    }
                }
                {
                    let (obj, ok) = info.uses[expr.sel]
                    if ok {
                        return (obj, nil)
                    }
                }
            }
        }
        return (nil, fmt::errorf("no object for %s", str))
    }
    for group in f.comments {
        for comment in group.list {
            let s = comment.text
            if s.length() >= 4 and strings::has_prefix(s, "/*") and strings::has_suffix(s, "*/") {
                let pos = comment.pos()
                let (expr, want_obj) = split(s[2..<s.length() - 2], "=>")
                let (obj, err) = check_expr(pos, expr)
                if err != nil {
                    t.common.errorf("%s: %s", fset.position(pos), err)
                    continue
                }
                if obj.string() != want_obj {
                    t.common.errorf("%s: checkExpr(%s) = %s, want %v", fset.position(pos), expr, obj, want_obj)
                }
            }
        }
    }
}

export function test_issue65898(mutable t: &testing::T) {
    const SRC = "\npackage p\nfunc _[A any](A) {}\n"
    let fset = token::new_file_set()
    let f = must_parse(fset, SRC)
    let mutable conf = types::Config {}
    let (pkg, err) = conf.check(pkg_name(SRC), fset, [f], nil)
    if err != nil {
        t.common.fatal(err)
    }
    for d in f.decls {
        {
            let (mutable fun, _) = try_as<&ast::FuncDecl>(d)
            if fun != nil {
                {
                    let err = types::check_expr(fset, pkg, fun.type.pos(), fun.type, nil)
                    if err == nil or not strings::contains(err.error(), "undefined") {
                        t.common.fatalf("got %s, want undefined error", err)
                    }
                }
                {
                    let err = types::check_expr(fset, pkg, fun.type.end(), fun.type, nil)
                    if err != nil {
                        t.common.fatal(err)
                    }
                }
            }
        }
    }
}
