// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module p

import x.ast
import x.parser
import x.token
import log

const SRC = "package p\n\nimport \"fmt\"\n\ntype T struct{ x int }\n\nfunc (t *T) M(n int) (r int) {\n\tdefer func() { r++ }()\n\tgo fmt.Println(n)\n\tif n > 0 {\n\t\tr = n\n\t} else {\n\t\tr = -n\n\t}\n\tfor i := 0; i < n; i++ {\n\t\tr += t.x\n\t}\n\tswitch v := any(n).(type) {\n\tcase int:\n\t\tr = v\n\t}\n\treturn\n}\n"

// Walk parses src and walks the syntax tree. ast.Walk converts each
// node to ast.Node, which looks up the itab in the itab table, and
// then compares that itab with the itab of the host in a type switch.
export function walk() {
    let (mutable f, mutable err) = parser::parse_file(token::new_file_set(), "src.go", SRC, parser::SKIP_OBJECT_RESOLUTION)
    if err != nil {
        log::fatal(err)
    }
    ast::inspect(f, function(_: ast::Node) -> boolean {
        return true
    })
}
