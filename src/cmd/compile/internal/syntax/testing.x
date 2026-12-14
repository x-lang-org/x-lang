// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file implements testing support.

// Translated from go1.27.5 src/cmd/compile/internal/syntax/testing.go
module syntax

import io
import regexp

// comments_do parses the given source and calls the provided handler for each
// comment or error. If the text provided to handler starts with a '/' it is
// the comment text; otherwise it is the error message.
export function comments_do(src: io::Reader, handler: (uint, uint, string) -> unit) {
    let mutable s = Scanner {}
    s.init(src, handler, COMMENTS)
    while s.tok != EOF {
        s.next()
    }
}

// comment_map collects all comments in the given src with comment text
// that matches the supplied regular expression rx and returns them as
// []Error lists in a map indexed by line number. The comment text is
// the comment with any comment markers ("//", "/*", or "*/") stripped.
// The position for each Error is the position of the token immediately
// preceding the comment and the Error message is the comment text,
// with all comments that are on the same line collected in a slice, in
// source order. If there is no preceding token (the matching comment
// appears at the beginning of the file), then the recorded position
// is unknown (line, col = 0, 0). If there are no matching comments,
// the result is nil.
export function comment_map(src: io::Reader, mutable rx: &regexp::Regexp) -> {uint: [ErrorValue]} {
    let mutable res: {uint: [ErrorValue]} = nil
    let base: &PosBase = nil
    let mutable prev = struct { line: uint, col: uint } {}
    let mutable s = Scanner {}
    s.init(src, function(_: uint, _: uint, mutable text: string) {
        if text[0] != '/' {
            return
        }
        if text[1] == '*' {
            text = text[..<text.length() - 2]
        }
        text = text[2..]
        if rx.match_string(text) {
            let pos = make_pos(base, prev.line, prev.col)
            let err = ErrorValue { pos: pos, msg: text }
            if res == nil {
                res = ({uint: [ErrorValue]})::new()
            }
            res[prev.line] = res[prev.line].appending(err)
        }
    }, COMMENTS)
    while s.tok != EOF {
        s.next()
        if s.tok == SEMI and s.lit != "semicolon" {
            continue
        }
        (prev.line, prev.col) = (s.line, s.col)
    }
    return res
}
