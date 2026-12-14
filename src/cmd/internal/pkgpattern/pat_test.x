// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/internal/pkgpattern/pat_test.go
module pkgpattern

import strings
import testing

let match_pattern_tests = "\n\tpattern ...\n\tmatch foo\n\n\tpattern net\n\tmatch net\n\tnot net/http\n\n\tpattern net/http\n\tmatch net/http\n\tnot net\n\n\tpattern net...\n\tmatch net net/http netchan\n\tnot not/http not/net/http\n\n\t# Special cases. Quoting docs:\n\n\t# First, /... at the end of the pattern can match an empty string,\n\t# so that net/... matches both net and packages in its subdirectories, like net/http.\n\tpattern net/...\n\tmatch net net/http\n\tnot not/http not/net/http netchan\n\n\t# Second, any slash-separated pattern element containing a wildcard never\n\t# participates in a match of the \"vendor\" element in the path of a vendored\n\t# package, so that ./... does not match packages in subdirectories of\n\t# ./vendor or ./mycode/vendor, but ./vendor/... and ./mycode/vendor/... do.\n\t# Note, however, that a directory named vendor that itself contains code\n\t# is not a vendored package: cmd/vendor would be a command named vendor,\n\t# and the pattern cmd/... matches it.\n\tpattern ./...\n\tmatch ./vendor ./mycode/vendor\n\tnot ./vendor/foo ./mycode/vendor/foo\n\n\tpattern ./vendor/...\n\tmatch ./vendor/foo ./vendor/foo/vendor\n\tnot ./vendor/foo/vendor/bar\n\n\tpattern mycode/vendor/...\n\tmatch mycode/vendor mycode/vendor/foo mycode/vendor/foo/vendor\n\tnot mycode/vendor/foo/vendor/bar\n\n\tpattern x/vendor/y\n\tmatch x/vendor/y\n\tnot x/vendor\n\n\tpattern x/vendor/y/...\n\tmatch x/vendor/y x/vendor/y/z x/vendor/y/vendor x/vendor/y/z/vendor\n\tnot x/vendor/y/vendor/z\n\n\tpattern .../vendor/...\n\tmatch x/vendor/y x/vendor/y/z x/vendor/y/vendor x/vendor/y/z/vendor\n"

export function test_match_pattern(t: &testing::T) {
    test_patterns(t, "MatchPattern", match_pattern_tests, function(pattern: string, name: string) -> boolean {
        return match_pattern(pattern)(name)
    })
}

let match_simple_pattern_tests = "\n\tpattern ...\n\tmatch foo\n\n\tpattern .../bar/.../baz\n\tmatch foo/bar/abc/baz\n\n\tpattern net\n\tmatch net\n\tnot net/http\n\n\tpattern net/http\n\tmatch net/http\n\tnot net\n\n\tpattern net...\n\tmatch net net/http netchan\n\tnot not/http not/net/http\n\n\t# Special cases. Quoting docs:\n\n\t# First, /... at the end of the pattern can match an empty string,\n\t# so that net/... matches both net and packages in its subdirectories, like net/http.\n\tpattern net/...\n\tmatch net net/http\n\tnot not/http not/net/http netchan\n"

export function test_simple_match_pattern(t: &testing::T) {
    test_patterns(t, "MatchSimplePattern", match_simple_pattern_tests, function(pattern: string, name: string) -> boolean {
        return match_simple_pattern(pattern)(name)
    })
}

let tree_can_match_pattern_tests = "\n\tpattern ...\n\tmatch foo\n\n\tpattern net\n\tmatch net\n\tnot net/http\n\n\tpattern net/http\n\tmatch net net/http\n\n\tpattern net...\n\tmatch net netchan net/http\n\tnot not/http not/net/http\n\n\tpattern net/...\n\tmatch net net/http\n\tnot not/http netchan\n\n\tpattern abc.../def\n\tmatch abcxyz\n\tnot xyzabc\n\n\tpattern x/y/z/...\n\tmatch x x/y x/y/z x/y/z/w\n\n\tpattern x/y/z\n\tmatch x x/y x/y/z\n\tnot x/y/z/w\n\n\tpattern x/.../y/z\n\tmatch x/a/b/c\n\tnot y/x/a/b/c\n"

export function test_tree_can_match_pattern(t: &testing::T) {
    test_patterns(t, "TreeCanMatchPattern", tree_can_match_pattern_tests, function(pattern: string, name: string) -> boolean {
        return tree_can_match_pattern(pattern)(name)
    })
}

let has_path_prefix_tests: [StringPairTest] = [StringPairTest { in1: "abc", in2: "a", out: false }, StringPairTest { in1: "a/bc", in2: "a", out: true }, StringPairTest { in1: "a", in2: "a", out: true }, StringPairTest { in1: "a/bc", in2: "a/", out: true }]

export function test_has_path_prefix(t: &testing::T) {
    test_string_pairs(t, "hasPathPrefix", has_path_prefix_tests, has_path_prefix)
}

struct StringPairTest {
    in1: string,
    in2: string,
    out: boolean,
}

function test_string_pairs(mutable t: &testing::T, name: string, tests: [StringPairTest], f: (string, string) -> boolean) {
    for tt in tests {
        {
            let out = f(tt.in1, tt.in2)
            if out != tt.out {
                t.common.errorf("%s(%q, %q) = %v, want %v", name, tt.in1, tt.in2, out, tt.out)
            }
        }
    }
}

function test_patterns(mutable t: &testing::T, name: string, tests: string, fn: (string, string) -> boolean) {
    let mutable patterns: [string] = nil
    for line in strings::split(tests, "\n") {
        {
            let i = strings::index(line, "#")
            if i >= 0 {
                line = line[..<i]
            }
        }
        let f = strings::fields(line)
        if f.length() == 0 {
            continue
        }
        when f[0] is {
            "pattern" => {
                patterns = f[1..]
            }
            "match" | "not" => {
                let want = f[0] == "match"
                for pattern in patterns {
                    for in in f[1..] {
                        if fn(pattern, in) != want {
                            t.common.errorf("%s(%q, %q) = %v, want %v", name, pattern, in, not want, want)
                        }
                    }
                }
            }
            _ => {
                t.common.fatalf("unknown directive %q", f[0])
            }
        }
    }
}
