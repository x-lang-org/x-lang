// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/strings/iter.go
module strings

import iter
import unicode
import unicode.utf8

// lines returns an iterator over the newline-terminated lines in the string s.
// The lines yielded by the iterator include their terminating newlines.
// If s is empty, the iterator yields no lines at all.
// If s does not end in a newline, the final yielded line will not end in a newline.
// It returns a single-use iterator.
export function lines(mutable s: string) -> iter::Seq<string> {
    return function(yield: (string) -> boolean) {
        while s.length() > 0 {
            let mutable line: string = ""
            {
                let i = index_byte(s, '\n')
                if i >= 0 {
                    (line, s) = (s[..<i + 1], s[i + 1..])
                } else {
                    (line, s) = (s, "")
                }
            }
            if not yield(line) {
                return
            }
        }
    }
}

// split_seq_inner is SplitSeq or SplitAfterSeq, configured by how many
// bytes of sep to include in the results (none or all).
function split_seq_inner(mutable s: string, sep: string, sep_save: integer) -> iter::Seq<string> {
    return function(yield: (string) -> boolean) {
        if sep.length() == 0 {
            while s.length() > 0 {
                let (_, size) = utf8::decode_rune_in_string(s)
                if not yield(s[..<size]) {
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
            if not yield(frag) {
                return
            }
            s = s[i + sep.length()..]
        }
        yield(s)
    }
}

// split_seq returns an iterator over all substrings of s separated by sep.
// The iterator yields the same strings that would be returned by [Split](s, sep),
// but without constructing the slice.
// It returns a single-use iterator.
export function split_seq(s: string, sep: string) -> iter::Seq<string> {
    return split_seq_inner(s, sep, 0)
}

// split_after_seq returns an iterator over substrings of s split after each instance of sep.
// The iterator yields the same strings that would be returned by [SplitAfter](s, sep),
// but without constructing the slice.
// It returns a single-use iterator.
export function split_after_seq(s: string, sep: string) -> iter::Seq<string> {
    return split_seq_inner(s, sep, sep.length())
}

// fields_seq returns an iterator over substrings of s split around runs of
// whitespace characters, as defined by `unicode::is_space`.
// The iterator yields the same strings that would be returned by [Fields](s),
// but without constructing the slice.
export function fields_seq(s: string) -> iter::Seq<string> {
    return function(yield: (string) -> boolean) {
        let mutable start = -1
        {
            let mutable i = 0
            while i < s.length() {
                let mutable size = 1
                let mutable r = s[i] as character
                let mutable is_space = ascii_space[s[i]] != 0
                if r >= utf8::RUNE_SELF {
                    (r, size) = utf8::decode_rune_in_string(s[i..])
                    is_space = unicode::is_space(r)
                }
                if is_space {
                    if start >= 0 {
                        if not yield(s[start..<i]) {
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
            yield(s[start..])
        }
    }
}

// fields_func_seq returns an iterator over substrings of s split around runs of
// Unicode code points satisfying f(c).
// The iterator yields the same strings that would be returned by [FieldsFunc](s),
// but without constructing the slice.
export function fields_func_seq(s: string, f: (character) -> boolean) -> iter::Seq<string> {
    return function(yield: (string) -> boolean) {
        let mutable start = -1
        {
            let mutable i = 0
            while i < s.length() {
                let (r, size) = utf8::decode_rune_in_string(s[i..])
                if f(r) {
                    if start >= 0 {
                        if not yield(s[start..<i]) {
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
            yield(s[start..])
        }
    }
}
