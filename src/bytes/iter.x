// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/bytes/iter.go
module bytes

import iter
import unicode
import unicode.utf8

// lines returns an iterator over the newline-terminated lines in the byte slice s.
// The lines yielded by the iterator include their terminating newlines.
// If s is empty, the iterator yields no lines at all.
// If s does not end in a newline, the final yielded line will not end in a newline.
// It returns a single-use iterator.
export function lines(mutable s: [byte]) -> iter::Seq<[byte]> {
    return function(yield: ([byte]) -> boolean) {
        while s.length() > 0 {
            let mutable line: [byte] = nil
            {
                let i = index_byte(s, '\n')
                if i >= 0 {
                    (line, s) = (s[..<i + 1], s[i + 1..])
                } else {
                    (line, s) = (s, nil)
                }
            }
            if not yield(line[..<line.length()].clip()) {
                return
            }
        }
    }
}

// split_seq_inner is SplitSeq or SplitAfterSeq, configured by how many
// bytes of sep to include in the results (none or all).
function split_seq_inner(mutable s: [byte], sep: [byte], sep_save: integer) -> iter::Seq<[byte]> {
    return function(yield: ([byte]) -> boolean) {
        if sep.length() == 0 {
            while s.length() > 0 {
                let (_, size) = utf8::decode_rune(s)
                if not yield(s[..<size].clip()) {
                    return
                }
                s = s[size..]
            }
            return
        }
        loop {
            let i = index(s, sep)
            if i < 0 {
                break
            }
            let frag = s[..<i + sep_save]
            if not yield(frag[..<frag.length()].clip()) {
                return
            }
            s = s[i + sep.length()..]
        }
        yield(s[..<s.length()].clip())
    }
}

// split_seq returns an iterator over all subslices of s separated by sep.
// The iterator yields the same subslices that would be returned by [Split](s, sep),
// but without constructing a new slice containing the subslices.
// It returns a single-use iterator.
export function split_seq(s: [byte], sep: [byte]) -> iter::Seq<[byte]> {
    return split_seq_inner(s, sep, 0)
}

// split_after_seq returns an iterator over subslices of s split after each instance of sep.
// The iterator yields the same subslices that would be returned by [SplitAfter](s, sep),
// but without constructing a new slice containing the subslices.
// It returns a single-use iterator.
export function split_after_seq(s: [byte], sep: [byte]) -> iter::Seq<[byte]> {
    return split_seq_inner(s, sep, sep.length())
}

// fields_seq returns an iterator over subslices of s split around runs of
// whitespace characters, as defined by `unicode::is_space`.
// The iterator yields the same subslices that would be returned by [Fields](s),
// but without constructing a new slice containing the subslices.
export function fields_seq(s: [byte]) -> iter::Seq<[byte]> {
    return function(yield: ([byte]) -> boolean) {
        let mutable start = -1
        {
            let mutable i = 0
            while i < s.length() {
                let mutable size = 1
                let mutable r = s[i] as character
                let mutable is_space = ascii_space[s[i]] != 0
                if r >= utf8::RUNE_SELF {
                    (r, size) = utf8::decode_rune(s[i..])
                    is_space = unicode::is_space(r)
                }
                if is_space {
                    if start >= 0 {
                        if not yield(s[start..<i].clip()) {
                            return
                        }
                        start = -1
                    }
                } else if start < 0 {
                    start = i
                }
                i += size
            }
        }
        if start >= 0 {
            yield(s[start..<s.length()].clip())
        }
    }
}

// fields_func_seq returns an iterator over subslices of s split around runs of
// Unicode code points satisfying f(c).
// The iterator yields the same subslices that would be returned by [FieldsFunc](s),
// but without constructing a new slice containing the subslices.
export function fields_func_seq(s: [byte], f: (character) -> boolean) -> iter::Seq<[byte]> {
    return function(yield: ([byte]) -> boolean) {
        let mutable start = -1
        {
            let mutable i = 0
            while i < s.length() {
                let (r, size) = utf8::decode_rune(s[i..])
                if f(r) {
                    if start >= 0 {
                        if not yield(s[start..<i].clip()) {
                            return
                        }
                        start = -1
                    }
                } else if start < 0 {
                    start = i
                }
                i += size
            }
        }
        if start >= 0 {
            yield(s[start..<s.length()].clip())
        }
    }
}
