// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package astutil provides various AST utility functions for gopls.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/internal/astutil/purge.go
module astutil

import bytes
import go.scanner
import go.token

// purge_func_bodies returns a copy of src in which the contents of each
// outermost {...} region have been deleted, except for struct and
// interface type bodies and the bodies of length-elided array
// literals ([...]T), whose element count is part of the type. It
// includes function bodies, function-literal bodies, and the bodies
// of slice, map, and explicitly-sized array composite literals (whose
// contents don't affect the type of the enclosing declaration). This
// reduces the amount of work required to parse the top-level
// declarations.
// PurgeFuncBodies does not preserve newlines or position information.
// Also, if the input is invalid, parsing the output of
// PurgeFuncBodies may result in a different tree due to its effects
// on parser error recovery.
export function purge_func_bodies(src: [byte]) -> [byte] {
    let mutable out = bytes::Buffer {}
    let mutable file = token::new_file_set().add_file("", -1, src.length())
    let mutable sc = scanner::Scanner {}
    sc.init(file, src, nil, 0)
    let mutable prev: token::Token = 0
    let mutable cursor: integer = 0
    let mutable braces: [token::Pos] = nil
    let mutable ellipsis: boolean = false
    loop {
        let (mutable pos, tok, _) = sc.scan()
        if tok == token::EOF {
            break
        }
        when tok is {
            token::COMMENT => {
            }
            token::SEMICOLON => {
                ellipsis = false
            }
            token::RBRACK => {
                if prev == token::ELLIPSIS {
                    ellipsis = true
                }
            }
            token::LBRACE => {
                if prev == token::STRUCT or prev == token::INTERFACE {
                    pos = -1
                } else if ellipsis {
                    pos = -1
                    ellipsis = false
                }
                braces = braces.appending(pos)
            }
            token::RBRACE => {
                {
                    let last = braces.length() - 1
                    if last >= 0 {
                        let top = braces[last]
                        braces = braces[..<last]
                        if top < 0 {
                        } else if braces.length() == 0 {
                            let start = file.offset(top)
                            let end = file.offset(pos)
                            out.write(src[cursor..<start + "{".length()])
                            cursor = end
                        }
                    }
                }
            }
        }
        prev = tok
    }
    out.write(src[cursor..])
    return out.bytes()
}
