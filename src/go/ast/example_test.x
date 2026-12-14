// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/go/ast/example_test.go
module ast_test

import fmt
import go.ast
import go.format
import go.parser
import go.token
import strings

// This example demonstrates how to inspect the AST of a Go program.
export function example_inspect() {
    let src = "\npackage p\nconst c = 1.0\nvar X = f(3.14)*2 + c\n"
    let mutable fset = token::new_file_set()
    let (f, err) = parser::parse_file(fset, "src.go", src, parser::SKIP_OBJECT_RESOLUTION)
    if err != nil {
        panic(err)
    }
    ast::inspect(f, function(n: ast::Node) -> boolean {
        let mutable s: string = ""
        when n is {
            &ast::BasicLit as x => {
                s = x.value
            }
            &ast::Ident as x => {
                s = x.name
            }
        }
        if s != "" {
            fmt::printf("%s:\t%s\n", fset.position(n.pos()), s)
        }
        return true
    })
}

// This example shows what an AST looks like when printed for debugging.
export function example_print() {
    let src = "\npackage main\nfunc main() {\n\tprintln(\"Hello, World!\")\n}\n"
    let fset = token::new_file_set()
    let (f, err) = parser::parse_file(fset, "", src, 0)
    if err != nil {
        panic(err)
    }
    ast::print(fset, f)
}

export function example_preorder() {
    let src = "\npackage p\n\nfunc f(x, y int) {\n\tprint(x + y)\n}\n"
    let fset = token::new_file_set()
    let (f, err) = parser::parse_file(fset, "", src, parser::SKIP_OBJECT_RESOLUTION)
    if err != nil {
        panic(err)
    }
    for n in ast::preorder(f) {
        let (id, ok) = try_as<&ast::Ident>(n)
        if not ok {
            continue
        }
        fmt::println(id.name)
    }
}

// This example illustrates how to remove a variable declaration
// in a Go program while maintaining correct comment association
// using an ast.CommentMap.
export function example_comment_map() {
    let src = "\n// This is the package comment.\npackage main\n\n// This comment is associated with the hello constant.\nconst hello = \"Hello, World!\" // line comment 1\n\n// This comment is associated with the foo variable.\nvar foo = hello // line comment 2\n\n// This comment is associated with the main function.\nfunc main() {\n\tfmt.Println(hello) // line comment 3\n}\n"
    let fset = token::new_file_set()
    let (mutable f, err) = parser::parse_file(fset, "src.go", src, parser::PARSE_COMMENTS | parser::SKIP_OBJECT_RESOLUTION)
    if err != nil {
        panic(err)
    }
    let cmap = ast::new_comment_map(fset, f, f.comments)
    for (i, decl) in f.decls {
        {
            let (gen, ok) = try_as<&ast::GenDecl>(decl)
            if ok and gen.tok == token::VAR {
                f.decls[i..].copy_from(f.decls[i + 1..])
                f.decls = f.decls[..<f.decls.length() - 1]
                break
            }
        }
    }
    f.comments = cmap.filter(f).comments()
    let mutable buf = strings::Builder {}
    {
        let err = format::node(&buf, fset, f)
        if err != nil {
            panic(err)
        }
    }
    fmt::printf("%s", buf.string())
}
