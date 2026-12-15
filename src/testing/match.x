// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/testing/match.x
module testing

import fmt
import os
import strconv
import strings
import sync

// Matcher sanitizes, uniques, and filters names of subtests and subbenchmarks.
struct Matcher {
    filter: FilterMatch,
    skip: FilterMatch,
    match_func: (string, string) -> (boolean, Error),
    mu: sync::Mutex,
    sub_names: {string: int32},
}

interface FilterMatch {
    private function matches(name: [string], match_string: (string, string) -> (boolean, Error)) -> (boolean, boolean)
    private function verify(name: string, match_string: (string, string) -> (boolean, Error)) -> Error
}

// SimpleMatch matches a test name if all of the pattern strings match in
// sequence.
type SimpleMatch = [string]

// AlternationMatch matches a test name if one of the alternations match.
type AlternationMatch = [FilterMatch]

// TODO: fix test_main to avoid race and improve caching, also allowing to
// eliminate this Mutex.
let mutable match_mutex: sync::Mutex

function all_matcher() -> &Matcher {
    return new_matcher(nil, "", "", "")
}

function new_matcher(match_string: (string, string) -> (boolean, Error), patterns: string, name: string, skips: string) -> &Matcher {
    let mutable filter: FilterMatch = nil
    let mutable skip: FilterMatch = nil
    if patterns == "" {
        filter = SimpleMatch::with_length(0)
    } else {
        filter = split_regexp(patterns)
        {
            let err = filter.verify(name, match_string)
            if err != nil {
                fmt::fprintf(os::stderr, "testing: invalid regexp for %s\n", err)
                os::exit(1)
            }
        }
    }
    if skips == "" {
        skip = AlternationMatch::with_length(0)
    } else {
        skip = split_regexp(skips)
        {
            let err = skip.verify("-test.skip", match_string)
            if err != nil {
                fmt::fprintf(os::stderr, "testing: invalid regexp for %v\n", err)
                os::exit(1)
            }
        }
    }
    return &Matcher { filter: filter, skip: skip, match_func: match_string, sub_names: ({string: int32})::new() }
}

function (mutable m: &Matcher).full_name(c: &Common, subname: string) -> (string, boolean, boolean) {
    let mutable name: string = ""
    let mutable ok: boolean = false
    let mutable partial: boolean = false
    name = subname
    m.mu.lock()
    defer m.mu.unlock()
    if c != nil and c.level > 0 {
        name = m.unique(c.name_field, rewrite(subname))
    }
    match_mutex.lock()
    defer match_mutex.unlock()
    let elem = strings::split(name, "/")
    (ok, partial) = m.filter.matches(elem, m.match_func)
    if not ok {
        return (name, false, false)
    }
    let (skip, partial_skip) = m.skip.matches(elem, m.match_func)
    if skip and not partial_skip {
        return (name, false, false)
    }
    return (name, ok, partial)
}

// Matcher.clear_sub_names clears the matcher's internal state, potentially freeing
// memory. After this is called, T.Name may return the same strings as it did
// for earlier subtests.
function (mutable m: &Matcher).clear_sub_names() {
    m.mu.lock()
    defer m.mu.unlock()
    m.sub_names.clear()
}

function (m: SimpleMatch).matches(name: [string], match_string: (string, string) -> (boolean, Error)) -> (boolean, boolean) {
    for (i, s) in name {
        if i >= m.length() {
            break
        }
        {
            let (ok, _) = match_string(m[i], s)
            if not ok {
                return (false, false)
            }
        }
    }
    return (true, name.length() < m.length())
}

function (mutable m: SimpleMatch).verify(name: string, match_string: (string, string) -> (boolean, Error)) -> Error {
    for (i, s) in m {
        m[i] = rewrite(s)
    }
    for (i, s) in m {
        {
            let (_, err) = match_string(s, "non-empty")
            if err != nil {
                return fmt::errorf("element %d of %s (%q): %s", i, name, s, err)
            }
        }
    }
    return nil
}

function (m: AlternationMatch).matches(name: [string], match_string: (string, string) -> (boolean, Error)) -> (boolean, boolean) {
    let mutable ok: boolean = false
    let mutable partial: boolean = false
    for m in m {
        {
            (ok, partial) = m.matches(name, match_string)
            if ok {
                return (ok, partial)
            }
        }
    }
    return (false, false)
}

function (m: AlternationMatch).verify(name: string, match_string: (string, string) -> (boolean, Error)) -> Error {
    for (i, m) in m {
        {
            let err = m.verify(name, match_string)
            if err != nil {
                return fmt::errorf("alternation %d of %s", i, err)
            }
        }
    }
    return nil
}

function split_regexp(mutable s: string) -> FilterMatch {
    let mutable a = SimpleMatch::with_capacity(strings::count(s, "/"))
    let mutable b = AlternationMatch::with_capacity(strings::count(s, "|"))
    let mutable cs = 0
    let mutable cp = 0
    {
        let mutable i = 0
        while i < s.length() {
            when s[i] is {
                '[' => {
                    cs += 1
                }
                ']' => {
                    {
                        cs -= 1
                        if cs < 0 {
                            cs = 0
                        }
                    }
                }
                '(' => {
                    if cs == 0 {
                        cp += 1
                    }
                }
                ')' => {
                    if cs == 0 {
                        cp -= 1
                    }
                }
                '\\' => {
                    i += 1
                }
                '/' => {
                    if cs == 0 and cp == 0 {
                        a = a.appending(s[..<i])
                        s = s[i + 1..]
                        i = 0
                        continue
                    }
                }
                '|' => {
                    if cs == 0 and cp == 0 {
                        a = a.appending(s[..<i])
                        s = s[i + 1..]
                        i = 0
                        b = b.appending(a)
                        a = SimpleMatch::with_capacity(a.length())
                        continue
                    }
                }
            }
            i += 1
        }
    }
    a = a.appending(s)
    if b.length() == 0 {
        return a
    }
    return b.appending(a)
}

// Matcher.unique creates a unique name for the given parent and subname by affixing it
// with one or more counts, if necessary.
function (mutable m: &Matcher).unique(parent: string, subname: string) -> string {
    let base = parent + "/" + subname
    loop {
        let n = m.sub_names[base]
        if n < 0 {
            panic("subtest count overflow")
        }
        m.sub_names[base] = n + 1
        if n == 0 and subname != "" {
            let (prefix, nn) = parse_subtest_number(base)
            if prefix.length() < base.length() and nn < m.sub_names[prefix] {
                continue
            }
            return base
        }
        let name = fmt::sprintf("%s#%02d", base, n)
        if m.sub_names[name] != 0 {
            continue
        }
        return name
    }
}

// parse_subtest_number splits a subtest name into a "#%02d"-formatted int32
// suffix (if present), and a prefix preceding that suffix (always).
function parse_subtest_number(s: string) -> (string, int32) {
    let mutable prefix: string = ""
    let i = strings::last_index(s, "#")
    if i < 0 {
        return (s, 0)
    }
    let mutable suffix: string = ""
    (prefix, suffix) = (s[..<i], s[i + 1..])
    if suffix.length() < 2 or (suffix.length() > 2 and suffix[0] == '0') {
        return (s, 0)
    }
    if suffix == "00" {
        if not strings::has_suffix(prefix, "/") {
            return (s, 0)
        }
    }
    let (n, err) = strconv::parse_int(suffix, 10, 32)
    if err != nil or n < 0 {
        return (s, 0)
    }
    return (prefix, n as int32)
}

// rewrite rewrites a subname to having only printable characters and no white
// space.
function rewrite(s: string) -> string {
    let mutable b = ([byte])::with_length(0)
    for r in s {
        when {
            is_space(r) => {
                b = b.appending('_')
            }
            not strconv::is_print(r) => {
                let s = strconv::quote_rune(r)
                b = b.extend(s[1..<s.length() - 1])
            }
            _ => {
                b = b.extend(r as string)
            }
        }
    }
    return b as string
}

function is_space(r: character) -> boolean {
    if r < 0x2000 {
        when r is {
            '\t' | '\n' | '\v' | '\f' | '\r' | ' ' | 0x85 | 0xA0 | 0x1680 => {
                return true
            }
        }
    } else {
        if r <= 0x200a {
            return true
        }
        when r is {
            0x2028 | 0x2029 | 0x202f | 0x205f | 0x3000 => {
                return true
            }
        }
    }
    return false
}
