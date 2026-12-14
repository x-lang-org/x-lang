// compile
// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue71680.x
module p

export struct Parser {}

export struct Node {}

type ParserState = (&Parser) -> ParserState

function parser_state_data(root: &Node) -> ParserState {
    return function(p: &Parser) -> ParserState {
        return parser_state_open_map(root)(p)
    }
}

function parser_state_open_map(root: &Node) -> ParserState {
    return function(p: &Parser) -> ParserState {
        when {
            p != nil => {
                return parser_state_data(root)(p)
            }
        }
        return parser_state_open_map(root)(p)
    }
}
