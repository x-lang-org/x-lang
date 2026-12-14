// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/go/parser/example_test.go
module parser_test

import fmt
import go.parser
import go.token

export function example_parse_file() {
    let fset = token::new_file_set()
    let src = "package foo\n\nimport (\n\t\"fmt\"\n\t\"time\"\n)\n\nfunc bar() {\n\tfmt.Println(time.Now())\n}"
    let (f, err) = parser::parse_file(fset, "", src, parser::IMPORTS_ONLY | parser::SKIP_OBJECT_RESOLUTION)
    if err != nil {
        fmt::println(err)
        return
    }
    for s in f.imports {
        fmt::println(s.path.value)
    }
}
