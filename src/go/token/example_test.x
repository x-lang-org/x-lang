// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/go/token/example_test.go
module token_test

import fmt
import go.ast
import go.parser
import go.token

export function example_retrieve_position_info() {
    let mutable fset = token::new_file_set()
    const SRC = "package main\n\nimport \"fmt\"\n\nimport \"go/token\"\n\n//line :1:5\ntype p = token.Pos\n\nconst bad = token.NoPos\n\n//line fake.go:42:11\nfunc ok(pos p) bool {\n\treturn pos != bad\n}\n\n/*line :7:9*/func main() {\n\tfmt.Println(ok(bad) == bad.IsValid())\n}\n"
    let (f, err) = parser::parse_file(fset, "main.go", SRC, parser::SKIP_OBJECT_RESOLUTION)
    if err != nil {
        fmt::println(err)
        return
    }
    for decl in f.decls {
        let pos = decl.pos()
        let rel_position = fset.position(pos)
        let abs_position = fset.position_for(pos, false)
        let mutable kind = "func"
        {
            let (gen, ok) = try_as<&ast::GenDecl>(decl)
            if ok {
                kind = gen.tok.string()
            }
        }
        let mutable fmt_position = rel_position.string()
        if rel_position != abs_position {
            fmt_position += "[" + abs_position.string() + "]"
        }
        fmt::printf("%s: %s\n", fmt_position, kind)
    }
}
