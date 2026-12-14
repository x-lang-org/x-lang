// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// To avoid a cyclic dependency with go/parser, this file is in a separate package.

// Translated from go1.27.5 src/go/ast/commentmap_test.go
module ast_test

import fmt
import go.ast as .
import go.parser
import go.token
import sort
import strings
import testing

const SRC = "\n// the very first comment\n\n// package p\npackage p /* the name is p */\n\n// imports\nimport (\n\t\"bytes\"     // bytes\n\t\"fmt\"       // fmt\n\t\"go/ast\"\n\t\"go/parser\"\n)\n\n// T\ntype T struct {\n\ta, b, c int // associated with a, b, c\n\t// associated with x, y\n\tx, y float64    // float values\n\tz    complex128 // complex value\n}\n// also associated with T\n\n// x\nvar x = 0 // x = 0\n// also associated with x\n\n// f1\nfunc f1() {\n\t/* associated with s1 */\n\ts1()\n\t// also associated with s1\n\t\n\t// associated with s2\n\t\n\t// also associated with s2\n\ts2() // line comment for s2\n}\n// associated with f1\n// also associated with f1\n\n// associated with f2\n\n// f2\nfunc f2() {\n}\n\nfunc f3() {\n\ti := 1 /* 1 */ + 2 // addition\n\t_ = i\n}\n\n// the very last comment\n"

// res maps a key of the form "line number: node type"
// to the associated comments' text.
let res = {
    " 5: *ast.File": "the very first comment\npackage p\n",
    " 5: *ast.Ident": " the name is p\n",
    " 8: *ast.GenDecl": "imports\n",
    " 9: *ast.ImportSpec": "bytes\n",
    "10: *ast.ImportSpec": "fmt\n",
    "16: *ast.GenDecl": "T\nalso associated with T\n",
    "17: *ast.Field": "associated with a, b, c\n",
    "19: *ast.Field": "associated with x, y\nfloat values\n",
    "20: *ast.Field": "complex value\n",
    "25: *ast.GenDecl": "x\nx = 0\nalso associated with x\n",
    "29: *ast.FuncDecl": "f1\nassociated with f1\nalso associated with f1\n",
    "31: *ast.ExprStmt": " associated with s1\nalso associated with s1\n",
    "37: *ast.ExprStmt": "associated with s2\nalso associated with s2\nline comment for s2\n",
    "45: *ast.FuncDecl": "associated with f2\nf2\n",
    "49: *ast.AssignStmt": "addition\n",
    "49: *ast.BasicLit": " 1\n",
    "50: *ast.Ident": "the very last comment\n",
}

function ctext(list: [&CommentGroup]) -> string {
    let mutable buf = strings::Builder {}
    for g in list {
        buf.write_string(g.text())
    }
    return buf.string()
}

export function test_comment_map(mutable t: &testing::T) {
    let mutable fset = token::new_file_set()
    let (f, err) = parser::parse_file(fset, "", SRC, parser::PARSE_COMMENTS | parser::SKIP_OBJECT_RESOLUTION)
    if err != nil {
        t.common.fatal(err)
    }
    let cmap = new_comment_map(fset, f, f.comments)
    for (n, list) in cmap {
        let key = fmt::sprintf("%2d: %T", fset.position(n.pos()).line, n)
        let got = ctext(list)
        let want = res[key]
        if got != want {
            t.common.errorf("%s: got %q; want %q", key, got, want)
        }
    }
    {
        let n = cmap.comments().length()
        if n != f.comments.length() {
            t.common.errorf("got %d comment groups in map; want %d", n, f.comments.length())
        }
    }
    // support code to update test:
    // set genMap to true to generate res map
    const GEN_MAP = false
    if GEN_MAP {
        let mutable out = ([string])::with_capacity(cmap.length())
        for (n, list) in cmap {
            out = out.appending(fmt::sprintf("\t\"%2d: %T\":\t%q,", fset.position(n.pos()).line, n, ctext(list)))
        }
        sort::strings(out)
        for s in out {
            fmt::println(s)
        }
    }
}

export function test_filter(mutable t: &testing::T) {
    let mutable fset = token::new_file_set()
    let (mutable f, err) = parser::parse_file(fset, "", SRC, parser::PARSE_COMMENTS | parser::SKIP_OBJECT_RESOLUTION)
    if err != nil {
        t.common.fatal(err)
    }
    let cmap = new_comment_map(fset, f, f.comments)
    for (i, decl) in f.decls {
        {
            let (gen, ok) = try_as<&GenDecl>(decl)
            if ok and gen.tok == token::VAR {
                f.decls[i..].copy_from(f.decls[i + 1..])
                f.decls = f.decls[..<f.decls.length() - 1]
                break
            }
        }
    }
    let cc = cmap.filter(f)
    for (n, list) in cc {
        let key = fmt::sprintf("%2d: %T", fset.position(n.pos()).line, n)
        let got = ctext(list)
        let want = res[key]
        if key == "25: *ast.GenDecl" or got != want {
            t.common.errorf("%s: got %q; want %q", key, got, want)
        }
    }
}
