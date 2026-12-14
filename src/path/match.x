// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/path/match.go
module path

import errors
import internal.bytealg
import unicode.utf8

// err_bad_pattern indicates a pattern was malformed.
export let err_bad_pattern = errors::new("syntax error in pattern")

// match reports whether name matches the shell pattern.
// The pattern syntax is:
// pattern:
// { term }
// term:
// '*'         matches any sequence of non-/ characters
// '?'         matches any single non-/ character
// '[' [ '^' ] { character-range } ']'
// character class (must be non-empty)
// c           matches character c (c != '*', '?', '\\', '[')
// '\\' c      matches character c
// character-range:
// c           matches character c (c != '\\', '-', ']')
// '\\' c      matches character c
// lo '-' hi   matches character c for lo <= c <= hi
// Match requires pattern to match all of name, not just a substring.
// The only possible returned error is `err_bad_pattern`, when pattern
// is malformed.
export function match(mutable pattern: string, mutable name: string) -> (boolean, Error) {
    label 'pattern:
    while pattern.length() > 0 {
        let mutable star: boolean = false
        let mutable chunk: string = ""
        (star, chunk, pattern) = scan_chunk(pattern)
        if star and chunk == "" {
            return (bytealg::index_byte_string(name, '/') < 0, nil)
        }
        let (t, ok, err) = match_chunk(chunk, name)
        if ok and (t.length() == 0 or pattern.length() > 0) {
            name = t
            continue
        }
        if err != nil {
            return (false, err)
        }
        if star {
            {
                let mutable i = 0
                while i < name.length() and name[i] != '/' {
                    let (t, ok, err) = match_chunk(chunk, name[i + 1..])
                    if ok {
                        if pattern.length() == 0 and t.length() > 0 {
                            i += 1
                            continue
                        }
                        name = t
                        continue 'pattern
                    }
                    if err != nil {
                        return (false, err)
                    }
                    i += 1
                }
            }
        }
        while pattern.length() > 0 {
            (_, chunk, pattern) = scan_chunk(pattern)
            {
                let (_, _, err) = match_chunk(chunk, "")
                if err != nil {
                    return (false, err)
                }
            }
        }
        return (false, nil)
    }
    return (name.length() == 0, nil)
}

// scan_chunk gets the next segment of pattern, which is a non-star string
// possibly preceded by a star.
function scan_chunk(mutable pattern: string) -> (boolean, string, string) {
    let mutable star: boolean = false
    while pattern.length() > 0 and pattern[0] == '*' {
        pattern = pattern[1..]
        star = true
    }
    let mutable inrange = false
    {
        let mutable i = 0
        while i < pattern.length() {
            when pattern[i] is {
                '\\' => {
                    if i + 1 < pattern.length() {
                        i += 1
                    }
                }
                '[' => {
                    inrange = true
                }
                ']' => {
                    inrange = false
                }
                '*' => {
                    if not inrange {
                        return (star, pattern[..<i], pattern[i..])
                    }
                }
            }
            i += 1
        }
    }
    return (star, pattern, "")
}

// match_chunk checks whether chunk matches the beginning of s.
// If so, it returns the remainder of s (after the match).
// Chunk is all single-character operators: literals, char classes, and ?.
function match_chunk(mutable chunk: string, mutable s: string) -> (string, boolean, Error) {
    let mutable err: Error = nil
    let mutable failed = false
    while chunk.length() > 0 {
        failed = failed or s.length() == 0
        when chunk[0] is {
            '[' => {
                let mutable r: character = '\0'
                if not failed {
                    let mutable n: integer = 0
                    (r, n) = utf8::decode_rune_in_string(s)
                    s = s[n..]
                }
                chunk = chunk[1..]
                let mutable negated = false
                if chunk.length() > 0 and chunk[0] == '^' {
                    negated = true
                    chunk = chunk[1..]
                }
                let mutable match = false
                let mutable nrange = 0
                loop {
                    if chunk.length() > 0 and chunk[0] == ']' and nrange > 0 {
                        chunk = chunk[1..]
                        break
                    }
                    let mutable lo: character = '\0'
                    let mutable hi: character = '\0'
                    {
                        (lo, chunk, err) = get_esc(chunk)
                        if err != nil {
                            return ("", false, err)
                        }
                    }
                    hi = lo
                    if chunk[0] == '-' {
                        {
                            (hi, chunk, err) = get_esc(chunk[1..])
                            if err != nil {
                                return ("", false, err)
                            }
                        }
                    }
                    match = match or (lo <= r and r <= hi)
                    nrange += 1
                }
                failed = failed or match == negated
            }
            '?' => {
                if not failed {
                    failed = s[0] == '/'
                    let (_, n) = utf8::decode_rune_in_string(s)
                    s = s[n..]
                }
                chunk = chunk[1..]
            }
            '\\' => {
                chunk = chunk[1..]
                if chunk.length() == 0 {
                    return ("", false, err_bad_pattern)
                }
                {
                    if not failed {
                        failed = chunk[0] != s[0]
                        s = s[1..]
                    }
                    chunk = chunk[1..]
                }
            }
            _ => {
                if not failed {
                    failed = chunk[0] != s[0]
                    s = s[1..]
                }
                chunk = chunk[1..]
            }
        }
    }
    if failed {
        return ("", false, nil)
    }
    return (s, true, nil)
}

// get_esc gets a possibly-escaped character from chunk, for a character class.
function get_esc(mutable chunk: string) -> (character, string, Error) {
    let mutable r: character = '\0'
    let mutable nchunk: string = ""
    let mutable err: Error = nil
    if chunk.length() == 0 or chunk[0] == '-' or chunk[0] == ']' {
        err = err_bad_pattern
        return (r, nchunk, err)
    }
    if chunk[0] == '\\' {
        chunk = chunk[1..]
        if chunk.length() == 0 {
            err = err_bad_pattern
            return (r, nchunk, err)
        }
    }
    let mutable n: integer = 0
    (r, n) = utf8::decode_rune_in_string(chunk)
    if r == utf8::RUNE_ERROR and n == 1 {
        err = err_bad_pattern
    }
    nchunk = chunk[n..]
    if nchunk.length() == 0 {
        err = err_bad_pattern
    }
    return (r, nchunk, err)
}
