// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/path/filepath/match.go
module filepath

import errors
import internal.filepathlite
import os
import runtime
import slices
import strings
import unicode.utf8

// err_bad_pattern indicates a pattern was malformed.
export let err_bad_pattern = errors::new("syntax error in pattern")

// match reports whether name matches the shell file name pattern.
// The pattern syntax is:
// pattern:
// { term }
// term:
// '*'         matches any sequence of non-Separator characters
// '?'         matches any single non-Separator character
// '[' [ '^' ] { character-range } ']'
// character class (must be non-empty)
// c           matches character c (c != '*', '?', '\\', '[')
// '\\' c      matches character c (except on Windows)
// character-range:
// c           matches character c (c != '\\', '-', ']')
// '\\' c      matches character c (except on Windows)
// lo '-' hi   matches character c for lo <= c <= hi
// Path segments in the pattern must be separated by `SEPARATOR`.
// Match requires pattern to match all of name, not just a substring.
// The only possible returned error is `err_bad_pattern`, when pattern
// is malformed.
// On Windows, escaping is disabled. Instead, '\\' is treated as
// path separator.
export function match(mutable pattern: string, mutable name: string) -> (boolean, Error) {
    label 'pattern:
    while pattern.length() > 0 {
        let mutable star: boolean = false
        let mutable chunk: string = ""
        (star, chunk, pattern) = scan_chunk(pattern)
        if star and chunk == "" {
            return (not strings::contains(name, SEPARATOR as string), nil)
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
                while i < name.length() and name[i] != SEPARATOR {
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
                    if runtime::GOOS != "windows" and i + 1 < pattern.length() {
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
                    failed = s[0] == SEPARATOR
                    let (_, n) = utf8::decode_rune_in_string(s)
                    s = s[n..]
                }
                chunk = chunk[1..]
            }
            '\\' => {
                if runtime::GOOS != "windows" {
                    chunk = chunk[1..]
                    if chunk.length() == 0 {
                        return ("", false, err_bad_pattern)
                    }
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
    if chunk[0] == '\\' and runtime::GOOS != "windows" {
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

// glob returns the names of all files matching pattern or nil
// if there is no matching file. The syntax of patterns is the same
// as in `match`. The pattern may describe hierarchical names such as
// /usr/*/bin/ed (assuming the `SEPARATOR` is '/').
// Glob ignores file system errors such as I/O errors reading directories.
// The only possible returned error is `err_bad_pattern`, when pattern
// is malformed.
export function glob(pattern: string) -> ([string], Error) {
    return glob_with_limit(pattern, 0)
}

function glob_with_limit(pattern: string, depth: integer) -> ([string], Error) {
    let mutable matches: [string] = nil
    let mutable err: Error = nil
    // This limit is used prevent stack exhaustion issues. See CVE-2022-30632.
    const PATH_SEPARATORS_LIMIT = 10000
    if depth == PATH_SEPARATORS_LIMIT {
        return (nil, err_bad_pattern)
    }
    {
        let (_, err) = match(pattern, "")
        if err != nil {
            return (nil, err)
        }
    }
    if not has_meta(pattern) {
        {
            (_, err) = os::lstat(pattern)
            if err != nil {
                return (nil, nil)
            }
        }
        return ([pattern], nil)
    }
    let (mutable dir, file) = split(pattern)
    let mutable volume_len = 0
    if runtime::GOOS == "windows" {
        (volume_len, dir) = clean_glob_path_windows(dir)
    } else {
        dir = clean_glob_path(dir)
    }
    if not has_meta(dir[volume_len..]) {
        return glob_inner(dir, file, nil)
    }
    if dir == pattern {
        return (nil, err_bad_pattern)
    }
    let mutable m: [string] = nil
    (m, err) = glob_with_limit(dir, depth + 1)
    if err != nil {
        return (matches, err)
    }
    for d in m {
        (matches, err) = glob_inner(d, file, matches)
        if err != nil {
            return (matches, err)
        }
    }
    return (matches, err)
}

// clean_glob_path prepares path for glob matching.
function clean_glob_path(path: string) -> string {
    when path is {
        "" => {
            return "."
        }
        SEPARATOR as string => {
            return path
        }
        _ => {
            return path[0..<path.length() - 1]
        }
    }
}

// clean_glob_path_windows is windows version of cleanGlobPath.
function clean_glob_path_windows(path: string) -> (integer, string) {
    let mutable vollen = filepathlite::volume_name_len(path)
    when {
        path == "" => {
            return (0, ".")
        }
        vollen + 1 == path.length() and os::is_path_separator(path[path.length() - 1]) => {
            return (vollen + 1, path)
        }
        vollen == path.length() and path.length() == 2 => {
            return (vollen, path + ".")
        }
        _ => {
            if vollen >= path.length() {
                vollen = path.length() - 1
            }
            return (vollen, path[0..<path.length() - 1])
        }
    }
}

// glob_inner searches for files matching pattern in the directory dir
// and appends them to matches. If the directory cannot be
// opened, it returns the existing matches. New matches are
// added in lexicographical order.
function glob_inner(dir: string, pattern: string, matches: [string]) -> ([string], Error) {
    let mutable m: [string] = nil
    let e: Error = nil
    m = matches
    let (fi, mutable err) = os::stat(dir)
    if err != nil {
        return (m, e)
    }
    if not fi.is_dir() {
        return (m, e)
    }
    let mutable d: &os::File = nil
    (d, err) = os::open(dir)
    if err != nil {
        return (m, e)
    }
    defer d.close()
    let (names, _) = d.readdirnames(-1)
    slices::sort(names)
    for n in names {
        let (matched, err) = match(pattern, n)
        if err != nil {
            return (m, err)
        }
        if matched {
            m = m.appending(join(dir, n))
        }
    }
    return (m, e)
}

// has_meta reports whether path contains any of the magic characters
// recognized by Match.
function has_meta(path: string) -> boolean {
    let mutable magic_chars = "*?["
    if runtime::GOOS != "windows" {
        magic_chars = "*?[\\"
    }
    return strings::contains_any(path, magic_chars)
}
