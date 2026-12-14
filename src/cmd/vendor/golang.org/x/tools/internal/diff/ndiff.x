// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/internal/diff/ndiff.go
module diff

import bytes as bytes_pkg
import strings as strings_pkg
import unicode.utf8
import "golang.org/x/tools/internal/diff/lcs"

// lines computes differences between two strings. All edits are at line boundaries.
export function lines(before: string, after: string) -> [Edit] {
    let (before_lines, b_offsets) = split_lines(before)
    let (after_lines, _) = split_lines(after)
    let diffs = lcs::diff_lines(before_lines, after_lines)
    let mutable res = ([Edit])::with_length(diffs.length())
    for (i, d) in diffs {
        res[i] = Edit { start: b_offsets[d.start], end: b_offsets[d.end], new: strings_pkg::join(after_lines[d.repl_start..<d.repl_end], "") }
    }
    return res
}

// strings computes the differences between two strings.
// The resulting edits respect character boundaries.
export function strings(before: string, after: string) -> [Edit] {
    if before == after {
        return nil
    }
    if is_ascii(before) and is_ascii(after) {
        return diff_ascii(before as [byte], after as [byte])
    }
    return diff_runes(before as [character], after as [character])
}

// bytes computes the differences between two byte slices.
// The resulting edits respect character boundaries.
export function bytes(before: [byte], after: [byte]) -> [Edit] {
    if bytes_pkg::equal(before, after) {
        return nil
    }
    if is_ascii(before) and is_ascii(after) {
        return diff_ascii(before, after)
    }
    return diff_runes(runes(before), runes(after))
}

function diff_ascii(before: [byte], after: [byte]) -> [Edit] {
    let diffs = lcs::diff_bytes(before, after)
    let mutable res = ([Edit])::with_length(diffs.length())
    for (i, d) in diffs {
        res[i] = Edit { start: d.start, end: d.end, new: after[d.repl_start..<d.repl_end] as string }
    }
    return res
}

function diff_runes(before: [character], after: [character]) -> [Edit] {
    let diffs = lcs::diff_runes(before, after)
    let mutable res = ([Edit])::with_length(diffs.length())
    let mutable last_end = 0
    let mutable utf8_len = 0
    for (i, d) in diffs {
        utf8_len += runes_len(before[last_end..<d.start])
        let start = utf8_len
        utf8_len += runes_len(before[d.start..<d.end])
        res[i] = Edit { start: start, end: utf8_len, new: after[d.repl_start..<d.repl_end] as string }
        last_end = d.end
    }
    return res
}

// characters is like []character(string(bytes)) without the duplicate allocation.
function runes(mutable bytes: [byte]) -> [character] {
    let n = utf8::rune_count(bytes)
    let mutable runes = ([character])::with_length(n)
    for i in 0..<n {
        let (r, sz) = utf8::decode_rune(bytes)
        bytes = bytes[sz..]
        runes[i] = r
    }
    return runes
}

// runes_len returns the length in bytes of the UTF-8 encoding of characters.
function runes_len(runes: [character]) -> integer {
    let mutable len: integer = 0
    for r in runes {
        len += utf8::rune_len(r)
    }
    return len
}

// is_ascii reports whether s contains only ASCII.
function is_ascii<S: string | [byte]>(s: S) -> boolean {
    {
        let mutable i = 0
        while i < s.length() {
            if s[i] >= utf8::RUNE_SELF {
                return false
            }
            i += 1
        }
    }
    return true
}
