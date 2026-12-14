// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/regexp/syntax/simplify_test.go
module syntax

import testing

let simplify_tests: [struct { export regexp: string, export simple: string }] = [
    struct { export regexp: string, export simple: string } { regexp: "a", simple: "a" },
    struct { export regexp: string, export simple: string } { regexp: "ab", simple: "ab" },
    struct { export regexp: string, export simple: string } { regexp: "a|b", simple: "[ab]" },
    struct { export regexp: string, export simple: string } { regexp: "ab|cd", simple: "ab|cd" },
    struct { export regexp: string, export simple: string } { regexp: "(ab)*", simple: "(ab)*" },
    struct { export regexp: string, export simple: string } { regexp: "(ab)+", simple: "(ab)+" },
    struct { export regexp: string, export simple: string } { regexp: "(ab)?", simple: "(ab)?" },
    struct { export regexp: string, export simple: string } { regexp: ".", simple: "(?s:.)" },
    struct { export regexp: string, export simple: string } { regexp: "^", simple: "(?m:^)" },
    struct { export regexp: string, export simple: string } { regexp: "$", simple: "(?m:$)" },
    struct { export regexp: string, export simple: string } { regexp: "[ac]", simple: "[ac]" },
    struct { export regexp: string, export simple: string } { regexp: "[^ac]", simple: "[^ac]" },
    struct { export regexp: string, export simple: string } { regexp: "[[:alnum:]]", simple: "[0-9A-Za-z]" },
    struct { export regexp: string, export simple: string } { regexp: "[[:alpha:]]", simple: "[A-Za-z]" },
    struct { export regexp: string, export simple: string } { regexp: "[[:blank:]]", simple: "[\\t ]" },
    struct { export regexp: string, export simple: string } { regexp: "[[:cntrl:]]", simple: "[\\x00-\\x1f\\x7f]" },
    struct { export regexp: string, export simple: string } { regexp: "[[:digit:]]", simple: "[0-9]" },
    struct { export regexp: string, export simple: string } { regexp: "[[:graph:]]", simple: "[!-~]" },
    struct { export regexp: string, export simple: string } { regexp: "[[:lower:]]", simple: "[a-z]" },
    struct { export regexp: string, export simple: string } { regexp: "[[:print:]]", simple: "[ -~]" },
    struct { export regexp: string, export simple: string } { regexp: "[[:punct:]]", simple: "[!-/:-@\\[-`\\{-~]" },
    struct { export regexp: string, export simple: string } { regexp: "[[:space:]]", simple: "[\\t-\\r ]" },
    struct { export regexp: string, export simple: string } { regexp: "[[:upper:]]", simple: "[A-Z]" },
    struct { export regexp: string, export simple: string } { regexp: "[[:xdigit:]]", simple: "[0-9A-Fa-f]" },
    struct { export regexp: string, export simple: string } { regexp: "\\d", simple: "[0-9]" },
    struct { export regexp: string, export simple: string } { regexp: "\\s", simple: "[\\t\\n\\f\\r ]" },
    struct { export regexp: string, export simple: string } { regexp: "\\w", simple: "[0-9A-Z_a-z]" },
    struct { export regexp: string, export simple: string } { regexp: "\\D", simple: "[^0-9]" },
    struct { export regexp: string, export simple: string } { regexp: "\\S", simple: "[^\\t\\n\\f\\r ]" },
    struct { export regexp: string, export simple: string } { regexp: "\\W", simple: "[^0-9A-Z_a-z]" },
    struct { export regexp: string, export simple: string } { regexp: "[\\d]", simple: "[0-9]" },
    struct { export regexp: string, export simple: string } { regexp: "[\\s]", simple: "[\\t\\n\\f\\r ]" },
    struct { export regexp: string, export simple: string } { regexp: "[\\w]", simple: "[0-9A-Z_a-z]" },
    struct { export regexp: string, export simple: string } { regexp: "[\\D]", simple: "[^0-9]" },
    struct { export regexp: string, export simple: string } { regexp: "[\\S]", simple: "[^\\t\\n\\f\\r ]" },
    struct { export regexp: string, export simple: string } { regexp: "[\\W]", simple: "[^0-9A-Z_a-z]" },
    struct { export regexp: string, export simple: string } { regexp: "a{1}", simple: "a" },
    struct { export regexp: string, export simple: string } { regexp: "a{2}", simple: "aa" },
    struct { export regexp: string, export simple: string } { regexp: "a{5}", simple: "aaaaa" },
    struct { export regexp: string, export simple: string } { regexp: "a{0,1}", simple: "a?" },
    struct { export regexp: string, export simple: string } { regexp: "(a){0,2}", simple: "(?:(a)(a)?)?" },
    struct { export regexp: string, export simple: string } { regexp: "(a){0,4}", simple: "(?:(a)(?:(a)(?:(a)(a)?)?)?)?" },
    struct { export regexp: string, export simple: string } { regexp: "(a){2,6}", simple: "(a)(a)(?:(a)(?:(a)(?:(a)(a)?)?)?)?" },
    struct { export regexp: string, export simple: string } { regexp: "a{0,2}", simple: "(?:aa?)?" },
    struct { export regexp: string, export simple: string } { regexp: "a{0,4}", simple: "(?:a(?:a(?:aa?)?)?)?" },
    struct { export regexp: string, export simple: string } { regexp: "a{2,6}", simple: "aa(?:a(?:a(?:aa?)?)?)?" },
    struct { export regexp: string, export simple: string } { regexp: "a{0,}", simple: "a*" },
    struct { export regexp: string, export simple: string } { regexp: "a{1,}", simple: "a+" },
    struct { export regexp: string, export simple: string } { regexp: "a{2,}", simple: "aa+" },
    struct { export regexp: string, export simple: string } { regexp: "a{5,}", simple: "aaaaa+" },
    struct { export regexp: string, export simple: string } { regexp: "(?:a{1,}){1,}", simple: "a+" },
    struct { export regexp: string, export simple: string } { regexp: "(a{1,}b{1,})", simple: "(a+b+)" },
    struct { export regexp: string, export simple: string } { regexp: "a{1,}|b{1,}", simple: "a+|b+" },
    struct { export regexp: string, export simple: string } { regexp: "(?:a{1,})*", simple: "(?:a+)*" },
    struct { export regexp: string, export simple: string } { regexp: "(?:a{1,})+", simple: "a+" },
    struct { export regexp: string, export simple: string } { regexp: "(?:a{1,})?", simple: "(?:a+)?" },
    struct { export regexp: string, export simple: string } { regexp: "", simple: "(?:)" },
    struct { export regexp: string, export simple: string } { regexp: "a{0}", simple: "(?:)" },
    struct { export regexp: string, export simple: string } { regexp: "[ab]", simple: "[ab]" },
    struct { export regexp: string, export simple: string } { regexp: "[abc]", simple: "[a-c]" },
    struct { export regexp: string, export simple: string } { regexp: "[a-za-za-z]", simple: "[a-z]" },
    struct { export regexp: string, export simple: string } { regexp: "[A-Za-zA-Za-z]", simple: "[A-Za-z]" },
    struct { export regexp: string, export simple: string } { regexp: "[ABCDEFGH]", simple: "[A-H]" },
    struct { export regexp: string, export simple: string } { regexp: "[AB-CD-EF-GH]", simple: "[A-H]" },
    struct { export regexp: string, export simple: string } { regexp: "[W-ZP-XE-R]", simple: "[E-Z]" },
    struct { export regexp: string, export simple: string } { regexp: "[a-ee-gg-m]", simple: "[a-m]" },
    struct { export regexp: string, export simple: string } { regexp: "[a-ea-ha-m]", simple: "[a-m]" },
    struct { export regexp: string, export simple: string } { regexp: "[a-ma-ha-e]", simple: "[a-m]" },
    struct { export regexp: string, export simple: string } { regexp: "[a-zA-Z0-9 -~]", simple: "[ -~]" },
    struct { export regexp: string, export simple: string } { regexp: "[^[:cntrl:][:^cntrl:]]", simple: "[^\\x00-\\x{10FFFF}]" },
    struct { export regexp: string, export simple: string } { regexp: "[[:cntrl:][:^cntrl:]]", simple: "(?s:.)" },
    struct { export regexp: string, export simple: string } { regexp: "(?i)A", simple: "(?i:A)" },
    struct { export regexp: string, export simple: string } { regexp: "(?i)a", simple: "(?i:A)" },
    struct { export regexp: string, export simple: string } { regexp: "(?i)[A]", simple: "(?i:A)" },
    struct { export regexp: string, export simple: string } { regexp: "(?i)[a]", simple: "(?i:A)" },
    struct { export regexp: string, export simple: string } { regexp: "(?i)K", simple: "(?i:K)" },
    struct { export regexp: string, export simple: string } { regexp: "(?i)k", simple: "(?i:K)" },
    struct { export regexp: string, export simple: string } { regexp: "(?i)\\x{212a}", simple: "(?i:K)" },
    struct { export regexp: string, export simple: string } { regexp: "(?i)[K]", simple: "[Kk\u212A]" },
    struct { export regexp: string, export simple: string } { regexp: "(?i)[k]", simple: "[Kk\u212A]" },
    struct { export regexp: string, export simple: string } { regexp: "(?i)[\\x{212a}]", simple: "[Kk\u212A]" },
    struct { export regexp: string, export simple: string } { regexp: "(?i)[a-z]", simple: "[A-Za-z\u017F\u212A]" },
    struct { export regexp: string, export simple: string } { regexp: "(?i)[\\x00-\\x{FFFD}]", simple: "[\\x00-\uFFFD]" },
    struct { export regexp: string, export simple: string } { regexp: "(?i)[\\x00-\\x{10FFFF}]", simple: "(?s:.)" },
    struct { export regexp: string, export simple: string } { regexp: "(a|b|c|)", simple: "([a-c]|(?:))" },
    struct { export regexp: string, export simple: string } { regexp: "(a|b|)", simple: "([ab]|(?:))" },
    struct { export regexp: string, export simple: string } { regexp: "(|)", simple: "()" },
    struct { export regexp: string, export simple: string } { regexp: "a()", simple: "a()" },
    struct { export regexp: string, export simple: string } { regexp: "(()|())", simple: "(()|())" },
    struct { export regexp: string, export simple: string } { regexp: "(a|)", simple: "(a|(?:))" },
    struct { export regexp: string, export simple: string } { regexp: "ab()cd()", simple: "ab()cd()" },
    struct { export regexp: string, export simple: string } { regexp: "()", simple: "()" },
    struct { export regexp: string, export simple: string } { regexp: "()*", simple: "()*" },
    struct { export regexp: string, export simple: string } { regexp: "()+", simple: "()+" },
    struct { export regexp: string, export simple: string } { regexp: "()?", simple: "()?" },
    struct { export regexp: string, export simple: string } { regexp: "(){0}", simple: "(?:)" },
    struct { export regexp: string, export simple: string } { regexp: "(){1}", simple: "()" },
    struct { export regexp: string, export simple: string } { regexp: "(){1,}", simple: "()+" },
    struct { export regexp: string, export simple: string } { regexp: "(){0,2}", simple: "(?:()()?)?" }
]

export function test_simplify(mutable t: &testing::T) {
    for tt in simplify_tests {
        let (mutable re, err) = parse(tt.regexp, MATCH_NL | (PERL & ~(ONE_LINE as Flags)))
        if err != nil {
            t.common.errorf("Parse(%#q) = error %v", tt.regexp, err)
            continue
        }
        let s = re.simplify().string()
        if s != tt.simple {
            t.common.errorf("Simplify(%#q) = %#q, want %#q", tt.regexp, s, tt.simple)
        }
    }
}
