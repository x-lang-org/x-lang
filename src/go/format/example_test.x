// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/go/format/example_test.x
module format_test

import bytes
import fmt
import go.format
import go.parser
import go.token
import log

export function example_node() {
    const EXPR = "(6+2*3)/4"
    let (node, mutable err) = parser::parse_expr(EXPR)
    if err != nil {
        log::fatal(err)
    }
    let fset = token::new_file_set()
    let mutable buf = bytes::Buffer {}
    err = format::node(&buf, fset, node)
    if err != nil {
        log::fatal(err)
    }
    fmt::println(buf.string())
}
