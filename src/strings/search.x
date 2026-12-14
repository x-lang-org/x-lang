// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/strings/search.go
module strings

// StringFinder efficiently finds strings in a source text. It's implemented
// using the Boyer-Moore string search algorithm:
// https://en.wikipedia.org/wiki/Boyer-Moore_string_search_algorithm
// https://www.cs.utexas.edu/~moore/publications/fstrpos.pdf (note: this aged
// document uses 1-based indexing)
struct StringFinder {
    pattern: string,
    bad_char_skip: [integer; 256],
    good_suffix_skip: [integer],
}

function make_string_finder(pattern: string) -> &StringFinder {
    let mutable f = &StringFinder { pattern: pattern, good_suffix_skip: ([integer])::with_length(pattern.length()) }
    let last = pattern.length() - 1
    for i in 0..<f.bad_char_skip.length() {
        f.bad_char_skip[i] = pattern.length()
    }
    {
        let mutable i = 0
        while i < last {
            f.bad_char_skip[pattern[i]] = last - i
            i += 1
        }
    }
    let mutable last_prefix = last
    {
        let mutable i = last
        while i >= 0 {
            if has_prefix(pattern, pattern[i + 1..]) {
                last_prefix = i + 1
            }
            f.good_suffix_skip[i] = last_prefix + last - i
            i -= 1
        }
    }
    {
        let mutable i = 0
        while i < last {
            let len_suffix = longest_common_suffix(pattern, pattern[1..<i + 1])
            if pattern[i - len_suffix] != pattern[last - len_suffix] {
                f.good_suffix_skip[last - len_suffix] = len_suffix + last - i
            }
            i += 1
        }
    }
    return f
}

function longest_common_suffix(a: string, b: string) -> integer {
    let mutable i: integer = 0
    while i < a.length() and i < b.length() {
        if a[a.length() - 1 - i] != b[b.length() - 1 - i] {
            break
        }
        i += 1
    }
    return i
}

// StringFinder.next returns the index in text of the first occurrence of the pattern. If
// the pattern is not found, it returns -1.
function (f: &StringFinder).next(text: string) -> integer {
    let mutable i = f.pattern.length() - 1
    while i < text.length() {
        let mutable j = f.pattern.length() - 1
        while j >= 0 and text[i] == f.pattern[j] {
            i -= 1
            j -= 1
        }
        if j < 0 {
            return i + 1
        }
        i += max(f.bad_char_skip[text[i]], f.good_suffix_skip[j])
    }
    return -1
}
