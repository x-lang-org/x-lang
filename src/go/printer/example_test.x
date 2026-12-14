// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/go/printer/example_test.go
module printer_test

import bytes
import fmt
import go.ast
import go.parser
import go.printer
import go.token
import strings

function parse_func(filename: string, functionname: string) -> (&ast::FuncDecl, &token::FileSet) {
    let mutable fun: &ast::FuncDecl = nil
    let mutable fset: &token::FileSet = nil
    fset = token::new_file_set()
    {
        let (file, err) = parser::parse_file(fset, filename, nil, parser::SKIP_OBJECT_RESOLUTION)
        if err == nil {
            for d in file.decls {
                {
                    let (f, ok) = try_as<&ast::FuncDecl>(d)
                    if ok and f.name.name == functionname {
                        fun = f
                        return (fun, fset)
                    }
                }
            }
        }
    }
    panic("function not found")
}

function print_self() {
    let (func_ast, fset) = parse_func("example_test.go", "printSelf")
    let mutable buf = bytes::Buffer {}
    printer::fprint(&buf, fset, func_ast.body)
    let mutable s = buf.string()
    s = s[1..<s.length() - 1]
    s = strings::trim_space(strings::replace_all(s, "\n\t", "\n"))
    fmt::println(s)
}

export function example_fprint() {
    print_self()
}
