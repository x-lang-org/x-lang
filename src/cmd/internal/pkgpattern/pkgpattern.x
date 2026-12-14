// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/internal/pkgpattern/pkgpattern.go
module pkgpattern

import regexp
import strings
import unicode.utf8

// TreeCanMatchPattern(pattern)(name) reports whether
// name or children of name can possibly match pattern.
// Pattern is the same limited glob accepted by MatchPattern.
export function tree_can_match_pattern(mutable pattern: string) -> (string) -> boolean {
    let mutable wild_card = false
    {
        let i = strings::index(pattern, "...")
        if i >= 0 {
            wild_card = true
            pattern = pattern[..<i]
        }
    }
    return function(name: string) -> boolean {
        return (name.length() <= pattern.length() and has_path_prefix(pattern, name)) or (wild_card and strings::has_prefix(name, pattern))
    }
}

// MatchPattern(pattern)(name) reports whether
// name matches pattern. Pattern is a limited glob
// pattern in which '...' means 'any string' and there
// is no other special syntax.
// Unfortunately, there are two special cases. Quoting "go help packages":
// First, /... at the end of the pattern can match an empty string,
// so that net/... matches both net and packages in its subdirectories, like net/http.
// Second, any slash-separated pattern element containing a wildcard never
// participates in a match of the "vendor" element in the path of a vendored
// package, so that ./... does not match packages in subdirectories of
// ./vendor or ./mycode/vendor, but ./vendor/... and ./mycode/vendor/... do.
// Note, however, that a directory named vendor that itself contains code
// is not a vendored package: cmd/vendor would be a command named vendor,
// and the pattern cmd/... matches it.
export function match_pattern(pattern: string) -> (string) -> boolean {
    return match_pattern_internal(pattern, true)
}

// match_simple_pattern returns a function that can be used to check
// whether a given name matches a pattern, where pattern is a limited
// glob pattern in which '...' means 'any string', with no other
// special syntax. There is one special case for MatchPatternSimple:
// according to the rules in "go help packages": a /... at the end of
// the pattern can match an empty string, so that net/... matches both
// net and packages in its subdirectories, like net/http.
export function match_simple_pattern(pattern: string) -> (string) -> boolean {
    return match_pattern_internal(pattern, false)
}

function match_pattern_internal(pattern: string, vendor_exclude: boolean) -> (string) -> boolean {
    const VENDOR_CHAR = "\x00"
    if (vendor_exclude and strings::contains(pattern, VENDOR_CHAR)) or not utf8::valid_string(pattern) {
        return function(name: string) -> boolean {
            return false
        }
    }
    let mutable re = regexp::quote_meta(pattern)
    let mutable wild = ".*"
    if vendor_exclude {
        wild = "[^" + VENDOR_CHAR + "]*"
        re = replace_vendor(re, VENDOR_CHAR)
        when {
            strings::has_suffix(re, "/" + VENDOR_CHAR + "/\\.\\.\\.") => {
                re = strings::trim_suffix(re, "/" + VENDOR_CHAR + "/\\.\\.\\.") + "(/vendor|/" + VENDOR_CHAR + "/\\.\\.\\.)"
            }
            re == VENDOR_CHAR + "/\\.\\.\\." => {
                re = "(/vendor|/" + VENDOR_CHAR + "/\\.\\.\\.)"
            }
        }
    }
    if strings::has_suffix(re, "/\\.\\.\\.") {
        re = strings::trim_suffix(re, "/\\.\\.\\.") + "(/\\.\\.\\.)?"
    }
    re = strings::replace_all(re, "\\.\\.\\.", wild)
    let mutable reg = regexp::must_compile("^" + re + "$")
    return function(mutable name: string) -> boolean {
        if vendor_exclude {
            if strings::contains(name, VENDOR_CHAR) {
                return false
            }
            name = replace_vendor(name, VENDOR_CHAR)
        }
        return reg.match_string(name)
    }
}

// has_path_prefix reports whether the path s begins with the
// elements in prefix.
function has_path_prefix(s: string, prefix: string) -> boolean {
    when {
        s.length() == prefix.length() => {
            return s == prefix
        }
        s.length() > prefix.length() => {
            if prefix != "" and prefix[prefix.length() - 1] == '/' {
                return strings::has_prefix(s, prefix)
            }
            return s[prefix.length()] == '/' and s[..<prefix.length()] == prefix
        }
        _ => {
            return false
        }
    }
}

// replace_vendor returns the result of replacing
// non-trailing vendor path elements in x with repl.
function replace_vendor(x: string, repl: string) -> string {
    if not strings::contains(x, "vendor") {
        return x
    }
    let mutable elem = strings::split(x, "/")
    {
        let mutable i = 0
        while i < elem.length() - 1 {
            if elem[i] == "vendor" {
                elem[i] = repl
            }
            i += 1
        }
    }
    return strings::join(elem, "/")
}
