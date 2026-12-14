// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/internal/astutil/stringlit.go
module astutil

import fmt
import go.ast
import go.token
import strconv
import unicode.utf8

// range_in_string_literal calculates the positional range within a string literal
// corresponding to the specified start and end byte offsets within the logical string.
export function range_in_string_literal(lit: &ast::BasicLit, start: integer, end: integer) -> (Range, Error) {
    let (start_pos, mutable err) = pos_in_string_literal(lit, start)
    if err != nil {
        return (Range {}, fmt::errorf("start: %v", err))
    }
    let mutable end_pos: token::Pos = 0
    (end_pos, err) = pos_in_string_literal(lit, end)
    if err != nil {
        return (Range {}, fmt::errorf("end: %v", err))
    }
    return (Range { start: start_pos, end_pos: end_pos }, nil)
}

// pos_in_string_literal returns the position within a string literal
// corresponding to the specified byte offset within the logical
// string that it denotes.
export function pos_in_string_literal(mutable lit: &ast::BasicLit, offset: integer) -> (token::Pos, Error) {
    let raw = lit.value
    let (value, err) = strconv::unquote(raw)
    if err != nil {
        return (0, err)
    }
    if not (0 <= offset and offset <= value.length()) {
        return (0, fmt::errorf("invalid offset"))
    }
    let (pos, _) = walk_string_literal(lit, lit.end(), offset)
    return (pos, nil)
}

// offset_in_string_literal returns the byte offset within the logical (unquoted)
// string corresponding to the specified source position.
export function offset_in_string_literal(lit: &ast::BasicLit, pos: token::Pos) -> (integer, Error) {
    if not node_contains_pos(lit, pos) {
        return (0, fmt::errorf("invalid position"))
    }
    let raw = lit.value
    let (value, err) = strconv::unquote(raw)
    if err != nil {
        return (0, err)
    }
    let (_, offset) = walk_string_literal(lit, pos, value.length())
    return (offset, nil)
}

// walk_string_literal iterates through the raw string literal to map between
// a file position and a logical byte offset. It stops when it reaches
// either the targetPos or the targetOffset.
// TODO(hxjiang): consider making an iterator.
function walk_string_literal(mutable lit: &ast::BasicLit, target_pos: token::Pos, target_offset: integer) -> (token::Pos, integer) {
    let mutable raw = lit.value
    let norm = (lit.end() - lit.pos()) as integer > lit.value.length()
    let quote = raw[0]
    raw = raw[1..<raw.length() - 1]
    let mutable i = 0
    let mutable pos = lit.pos() + 1
    while raw != "" {
        let (r, _, rest, _) = strconv::unquote_char(raw, quote)
        let sz = raw.length() - rest.length()
        let mutable next_pos = pos + (sz as token::Pos)
        if norm and r == '\n' {
            next_pos += 1
        }
        let next_i = i + utf8::rune_len(r)
        if next_pos > target_pos or next_i > target_offset {
            break
        }
        raw = raw[sz..]
        i = next_i
        pos = next_pos
    }
    return (pos, i)
}
