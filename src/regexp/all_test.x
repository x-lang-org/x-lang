// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/regexp/all_test.go
module regexp

import bytes
import reflect
import regexp.syntax
import slices
import strings
import testing
import unicode.utf8

let good_re = [
    "", ".", "^.$", "a", "a*", "a+", "a?", "a|b", "a*|b*", "(a*|b)(c*|d)", "[a-z]",
    "[a-abc-c\\-\\]\\[]", "[a-z]+", "[abc]", "[^1234]", "[^\\n]", "\\!\\\\"
]

struct StringError {
    re: string,
    err: string,
}

let bad_re: [StringError] = [
    StringError { re: "*", err: "missing argument to repetition operator: `*`" },
    StringError { re: "+", err: "missing argument to repetition operator: `+`" },
    StringError { re: "?", err: "missing argument to repetition operator: `?`" },
    StringError { re: "(abc", err: "missing closing ): `(abc`" },
    StringError { re: "abc)", err: "unexpected ): `abc)`" },
    StringError { re: "x[a-z", err: "missing closing ]: `[a-z`" },
    StringError { re: "[z-a]", err: "invalid character class range: `z-a`" },
    StringError { re: "abc\\", err: "trailing backslash at end of expression" },
    StringError { re: "a**", err: "invalid nested repetition operator: `**`" },
    StringError { re: "a*+", err: "invalid nested repetition operator: `*+`" },
    StringError { re: "\\x", err: "invalid escape sequence: `\\x`" },
    StringError { re: strings::repeat("\\pL", 27000), err: "expression too large" }
]

function compile_test(mutable t: &testing::T, expr: string, error: string) -> &Regexp {
    let (re, err) = compile(expr)
    if error == "" and err != nil {
        t.common.error("compiling `", expr, "`; unexpected error: ", err.error())
    }
    if error != "" and err == nil {
        t.common.error("compiling `", expr, "`; missing error")
    } else if error != "" and not strings::contains(err.error(), error) {
        t.common.error("compiling `", expr, "`; wrong error: ", err.error(), "; want ", error)
    }
    return re
}

export function test_good_compile(t: &testing::T) {
    {
        let mutable i = 0
        while i < good_re.length() {
            compile_test(t, good_re[i], "")
            i += 1
        }
    }
}

export function test_bad_compile(t: &testing::T) {
    {
        let mutable i = 0
        while i < bad_re.length() {
            compile_test(t, bad_re[i].re, bad_re[i].err)
            i += 1
        }
    }
}

function match_test(mutable t: &testing::T, test: &FindTest) {
    if test.max == 0 {
        return
    }
    let mutable re = compile_test(t, test.pat, "")
    if re == nil {
        return
    }
    let mutable m = re.match_string(test.text)
    if m != (test.matches.length() > 0) {
        t.common.errorf("MatchString failure on %s: %t should be %t", test, m, test.matches.length() > 0)
    }
    m = re.match(test.text as [byte])
    if m != (test.matches.length() > 0) {
        t.common.errorf("Match failure on %s: %t should be %t", test, m, test.matches.length() > 0)
    }
}

export function test_match(t: &testing::T) {
    for test in find_tests {
        match_test(t, &test)
    }
}

function match_function_test(mutable t: &testing::T, test: &FindTest) {
    let (m, err) = match_string(test.pat, test.text)
    if err == nil {
        return
    }
    if m != (test.matches.length() > 0) {
        t.common.errorf("Match failure on %s: %t should be %t", test, m, test.matches.length() > 0)
    }
}

export function test_match_function(t: &testing::T) {
    for test in find_tests {
        match_function_test(t, &test)
    }
}

function copy_match_test(mutable t: &testing::T, test: &FindTest) {
    let mutable re = compile_test(t, test.pat, "")
    if re == nil {
        return
    }
    let m1 = re.match_string(test.text)
    let m2 = re.copy().match_string(test.text)
    if m1 != m2 {
        t.common.errorf("Copied Regexp match failure on %s: original gave %t; copy gave %t; should be %t", test, m1, m2, test.matches.length() > 0)
    }
}

export function test_copy_match(t: &testing::T) {
    for test in find_tests {
        copy_match_test(t, &test)
    }
}

export struct ReplaceTest {
    pattern: string,
    replacement: string,
    input: string,
    output: string,
}

let replace_tests: [ReplaceTest] = [ReplaceTest { pattern: "", replacement: "", input: "", output: "" }, ReplaceTest { pattern: "", replacement: "x", input: "", output: "x" }, ReplaceTest { pattern: "", replacement: "", input: "abc", output: "abc" }, ReplaceTest { pattern: "", replacement: "x", input: "abc", output: "xaxbxcx" }, ReplaceTest { pattern: "b", replacement: "", input: "", output: "" }, ReplaceTest { pattern: "b", replacement: "x", input: "", output: "" }, ReplaceTest { pattern: "b", replacement: "", input: "abc", output: "ac" }, ReplaceTest { pattern: "b", replacement: "x", input: "abc", output: "axc" }, ReplaceTest { pattern: "y", replacement: "", input: "", output: "" }, ReplaceTest { pattern: "y", replacement: "x", input: "", output: "" }, ReplaceTest { pattern: "y", replacement: "", input: "abc", output: "abc" }, ReplaceTest { pattern: "y", replacement: "x", input: "abc", output: "abc" }, ReplaceTest { pattern: "[a-c]*", replacement: "x", input: "\u65e5", output: "x\u65e5x" }, ReplaceTest { pattern: "[^\u65e5]", replacement: "x", input: "abc\u65e5def", output: "xxx\u65e5xxx" }, ReplaceTest { pattern: "^[a-c]*", replacement: "x", input: "abcdabc", output: "xdabc" }, ReplaceTest { pattern: "[a-c]*$", replacement: "x", input: "abcdabc", output: "abcdx" }, ReplaceTest { pattern: "^[a-c]*$", replacement: "x", input: "abcdabc", output: "abcdabc" }, ReplaceTest { pattern: "^[a-c]*", replacement: "x", input: "abc", output: "x" }, ReplaceTest { pattern: "[a-c]*$", replacement: "x", input: "abc", output: "x" }, ReplaceTest { pattern: "^[a-c]*$", replacement: "x", input: "abc", output: "x" }, ReplaceTest { pattern: "^[a-c]*", replacement: "x", input: "dabce", output: "xdabce" }, ReplaceTest { pattern: "[a-c]*$", replacement: "x", input: "dabce", output: "dabcex" }, ReplaceTest { pattern: "^[a-c]*$", replacement: "x", input: "dabce", output: "dabce" }, ReplaceTest { pattern: "^[a-c]*", replacement: "x", input: "", output: "x" }, ReplaceTest { pattern: "[a-c]*$", replacement: "x", input: "", output: "x" }, ReplaceTest { pattern: "^[a-c]*$", replacement: "x", input: "", output: "x" }, ReplaceTest { pattern: "^[a-c]+", replacement: "x", input: "abcdabc", output: "xdabc" }, ReplaceTest { pattern: "[a-c]+$", replacement: "x", input: "abcdabc", output: "abcdx" }, ReplaceTest { pattern: "^[a-c]+$", replacement: "x", input: "abcdabc", output: "abcdabc" }, ReplaceTest { pattern: "^[a-c]+", replacement: "x", input: "abc", output: "x" }, ReplaceTest { pattern: "[a-c]+$", replacement: "x", input: "abc", output: "x" }, ReplaceTest { pattern: "^[a-c]+$", replacement: "x", input: "abc", output: "x" }, ReplaceTest { pattern: "^[a-c]+", replacement: "x", input: "dabce", output: "dabce" }, ReplaceTest { pattern: "[a-c]+$", replacement: "x", input: "dabce", output: "dabce" }, ReplaceTest { pattern: "^[a-c]+$", replacement: "x", input: "dabce", output: "dabce" }, ReplaceTest { pattern: "^[a-c]+", replacement: "x", input: "", output: "" }, ReplaceTest { pattern: "[a-c]+$", replacement: "x", input: "", output: "" }, ReplaceTest { pattern: "^[a-c]+$", replacement: "x", input: "", output: "" }, ReplaceTest { pattern: "abc", replacement: "def", input: "abcdefg", output: "defdefg" }, ReplaceTest { pattern: "bc", replacement: "BC", input: "abcbcdcdedef", output: "aBCBCdcdedef" }, ReplaceTest { pattern: "abc", replacement: "", input: "abcdabc", output: "d" }, ReplaceTest { pattern: "x", replacement: "xXx", input: "xxxXxxx", output: "xXxxXxxXxXxXxxXxxXx" }, ReplaceTest { pattern: "abc", replacement: "d", input: "", output: "" }, ReplaceTest { pattern: "abc", replacement: "d", input: "abc", output: "d" }, ReplaceTest { pattern: ".+", replacement: "x", input: "abc", output: "x" }, ReplaceTest { pattern: "[a-c]*", replacement: "x", input: "def", output: "xdxexfx" }, ReplaceTest { pattern: "[a-c]+", replacement: "x", input: "abcbcdcdedef", output: "xdxdedef" }, ReplaceTest { pattern: "[a-c]*", replacement: "x", input: "abcbcdcdedef", output: "xdxdxexdxexfx" }, ReplaceTest { pattern: "a+", replacement: "($0)", input: "banana", output: "b(a)n(a)n(a)" }, ReplaceTest { pattern: "a+", replacement: "(${0})", input: "banana", output: "b(a)n(a)n(a)" }, ReplaceTest { pattern: "a+", replacement: "(${0})$0", input: "banana", output: "b(a)an(a)an(a)a" }, ReplaceTest { pattern: "a+", replacement: "(${0})$0", input: "banana", output: "b(a)an(a)an(a)a" }, ReplaceTest { pattern: "hello, (.+)", replacement: "goodbye, ${1}", input: "hello, world", output: "goodbye, world" }, ReplaceTest { pattern: "hello, (.+)", replacement: "goodbye, $1x", input: "hello, world", output: "goodbye, " }, ReplaceTest { pattern: "hello, (.+)", replacement: "goodbye, ${1}x", input: "hello, world", output: "goodbye, worldx" }, ReplaceTest {
    pattern: "hello, (.+)",
    replacement: "<$0><$1><$2><$3>",
    input: "hello, world",
    output: "<hello, world><world><><>",
}, ReplaceTest {
    pattern: "hello, (?P<noun>.+)",
    replacement: "goodbye, $noun!",
    input: "hello, world",
    output: "goodbye, world!",
}, ReplaceTest {
    pattern: "hello, (?P<noun>.+)",
    replacement: "goodbye, ${noun}",
    input: "hello, world",
    output: "goodbye, world",
}, ReplaceTest { pattern: "(?P<x>hi)|(?P<x>bye)", replacement: "$x$x$x", input: "hi", output: "hihihi" }, ReplaceTest { pattern: "(?P<x>hi)|(?P<x>bye)", replacement: "$x$x$x", input: "bye", output: "byebyebye" }, ReplaceTest { pattern: "(?P<x>hi)|(?P<x>bye)", replacement: "$xyz", input: "hi", output: "" }, ReplaceTest { pattern: "(?P<x>hi)|(?P<x>bye)", replacement: "${x}yz", input: "hi", output: "hiyz" }, ReplaceTest { pattern: "(?P<x>hi)|(?P<x>bye)", replacement: "hello $$x", input: "hi", output: "hello $x" }, ReplaceTest { pattern: "a+", replacement: "${oops", input: "aaa", output: "${oops" }, ReplaceTest { pattern: "a+", replacement: "$$", input: "aaa", output: "$" }, ReplaceTest { pattern: "a+", replacement: "$", input: "aaa", output: "$" }, ReplaceTest { pattern: "(x)?", replacement: "$1", input: "123", output: "123" }, ReplaceTest { pattern: "abc", replacement: "$1", input: "123", output: "123" }, ReplaceTest { pattern: "(a)(b){0}(c)", replacement: ".$1|$3.", input: "xacxacx", output: "x.a|c.x.a|c.x" }, ReplaceTest { pattern: "(a)(((b))){0}c", replacement: ".$1.", input: "xacxacx", output: "x.a.x.a.x" }, ReplaceTest {
    pattern: "((a(b){0}){3}){5}(h)",
    replacement: "y caramb$2",
    input: "say aaaaaaaaaaaaaaaah",
    output: "say ay caramba",
}, ReplaceTest {
    pattern: "((a(b){0}){3}){5}h",
    replacement: "y caramb$2",
    input: "say aaaaaaaaaaaaaaaah",
    output: "say ay caramba",
}]

let replace_literal_tests: [ReplaceTest] = [ReplaceTest { pattern: "a+", replacement: "($0)", input: "banana", output: "b($0)n($0)n($0)" }, ReplaceTest { pattern: "a+", replacement: "(${0})", input: "banana", output: "b(${0})n(${0})n(${0})" }, ReplaceTest { pattern: "a+", replacement: "(${0})$0", input: "banana", output: "b(${0})$0n(${0})$0n(${0})$0" }, ReplaceTest { pattern: "a+", replacement: "(${0})$0", input: "banana", output: "b(${0})$0n(${0})$0n(${0})$0" }, ReplaceTest { pattern: "hello, (.+)", replacement: "goodbye, ${1}", input: "hello, world", output: "goodbye, ${1}" }, ReplaceTest {
    pattern: "hello, (?P<noun>.+)",
    replacement: "goodbye, $noun!",
    input: "hello, world",
    output: "goodbye, $noun!",
}, ReplaceTest {
    pattern: "hello, (?P<noun>.+)",
    replacement: "goodbye, ${noun}",
    input: "hello, world",
    output: "goodbye, ${noun}",
}, ReplaceTest { pattern: "(?P<x>hi)|(?P<x>bye)", replacement: "$x$x$x", input: "hi", output: "$x$x$x" }, ReplaceTest { pattern: "(?P<x>hi)|(?P<x>bye)", replacement: "$x$x$x", input: "bye", output: "$x$x$x" }, ReplaceTest { pattern: "(?P<x>hi)|(?P<x>bye)", replacement: "$xyz", input: "hi", output: "$xyz" }, ReplaceTest { pattern: "(?P<x>hi)|(?P<x>bye)", replacement: "${x}yz", input: "hi", output: "${x}yz" }, ReplaceTest { pattern: "(?P<x>hi)|(?P<x>bye)", replacement: "hello $$x", input: "hi", output: "hello $$x" }, ReplaceTest { pattern: "a+", replacement: "${oops", input: "aaa", output: "${oops" }, ReplaceTest { pattern: "a+", replacement: "$$", input: "aaa", output: "$$" }, ReplaceTest { pattern: "a+", replacement: "$", input: "aaa", output: "$" }]

export struct ReplaceFuncTest {
    pattern: string,
    replacement: (string) -> string,
    input: string,
    output: string,
}

let replace_func_tests: [ReplaceFuncTest] = [ReplaceFuncTest {
    pattern: "[a-c]",
    replacement: function(s: string) -> string {
        return "x" + s + "y"
    },
    input: "defabcdef",
    output: "defxayxbyxcydef",
}, ReplaceFuncTest {
    pattern: "[a-c]+",
    replacement: function(s: string) -> string {
        return "x" + s + "y"
    },
    input: "defabcdef",
    output: "defxabcydef",
}, ReplaceFuncTest {
    pattern: "[a-c]*",
    replacement: function(s: string) -> string {
        return "x" + s + "y"
    },
    input: "defabcdef",
    output: "xydxyexyfxabcydxyexyfxy",
}]

export function test_replace_all(mutable t: &testing::T) {
    for tc in replace_tests {
        let (mutable re, err) = compile(tc.pattern)
        if err != nil {
            t.common.errorf("Unexpected error compiling %q: %v", tc.pattern, err)
            continue
        }
        let mutable actual = re.replace_all_string(tc.input, tc.replacement)
        if actual != tc.output {
            t.common.errorf("%q.ReplaceAllString(%q,%q) = %q; want %q", tc.pattern, tc.input, tc.replacement, actual, tc.output)
        }
        actual = re.replace_all(tc.input as [byte], tc.replacement as [byte]) as string
        if actual != tc.output {
            t.common.errorf("%q.ReplaceAll(%q,%q) = %q; want %q", tc.pattern, tc.input, tc.replacement, actual, tc.output)
        }
    }
}

export function test_replace_all_literal(mutable t: &testing::T) {
    for tc in replace_tests {
        if strings::contains(tc.replacement, "$") {
            continue
        }
        let (mutable re, err) = compile(tc.pattern)
        if err != nil {
            t.common.errorf("Unexpected error compiling %q: %v", tc.pattern, err)
            continue
        }
        let mutable actual = re.replace_all_literal_string(tc.input, tc.replacement)
        if actual != tc.output {
            t.common.errorf("%q.ReplaceAllLiteralString(%q,%q) = %q; want %q", tc.pattern, tc.input, tc.replacement, actual, tc.output)
        }
        actual = re.replace_all_literal(tc.input as [byte], tc.replacement as [byte]) as string
        if actual != tc.output {
            t.common.errorf("%q.ReplaceAllLiteral(%q,%q) = %q; want %q", tc.pattern, tc.input, tc.replacement, actual, tc.output)
        }
    }
    for tc in replace_literal_tests {
        let (mutable re, err) = compile(tc.pattern)
        if err != nil {
            t.common.errorf("Unexpected error compiling %q: %v", tc.pattern, err)
            continue
        }
        let mutable actual = re.replace_all_literal_string(tc.input, tc.replacement)
        if actual != tc.output {
            t.common.errorf("%q.ReplaceAllLiteralString(%q,%q) = %q; want %q", tc.pattern, tc.input, tc.replacement, actual, tc.output)
        }
        actual = re.replace_all_literal(tc.input as [byte], tc.replacement as [byte]) as string
        if actual != tc.output {
            t.common.errorf("%q.ReplaceAllLiteral(%q,%q) = %q; want %q", tc.pattern, tc.input, tc.replacement, actual, tc.output)
        }
    }
}

export function test_replace_all_func(mutable t: &testing::T) {
    for tc in replace_func_tests {
        let (mutable re, err) = compile(tc.pattern)
        if err != nil {
            t.common.errorf("Unexpected error compiling %q: %v", tc.pattern, err)
            continue
        }
        let mutable actual = re.replace_all_string_func(tc.input, tc.replacement)
        if actual != tc.output {
            t.common.errorf("%q.ReplaceFunc(%q,fn) = %q; want %q", tc.pattern, tc.input, actual, tc.output)
        }
        actual = re.replace_all_func(tc.input as [byte], function(s: [byte]) -> [byte] {
            return tc.replacement(s as string) as [byte]
        }) as string
        if actual != tc.output {
            t.common.errorf("%q.ReplaceFunc(%q,fn) = %q; want %q", tc.pattern, tc.input, actual, tc.output)
        }
    }
}

export struct MetaTest {
    pattern: string,
    output: string,
    literal: string,
    is_literal: boolean,
}

let meta_tests: [MetaTest] = [MetaTest { pattern: "", output: "", literal: "", is_literal: true }, MetaTest { pattern: "foo", output: "foo", literal: "foo", is_literal: true }, MetaTest { pattern: "日本語+", output: "日本語\\+", literal: "日本語", is_literal: false }, MetaTest { pattern: "foo\\.\\$", output: "foo\\\\\\.\\\\\\$", literal: "foo.$", is_literal: true }, MetaTest { pattern: "foo.\\$", output: "foo\\.\\\\\\$", literal: "foo", is_literal: false }, MetaTest {
    pattern: "!@#$%^&*()_+-=[{]}\\|,<.>/?~",
    output: "!@#\\$%\\^&\\*\\(\\)_\\+-=\\[\\{\\]\\}\\\\\\|,<\\.>/\\?~",
    literal: "!@#",
    is_literal: false,
}]

let literal_prefix_tests: [MetaTest] = [
    MetaTest { pattern: "^0^0$", output: "", literal: "0", is_literal: false },
    MetaTest { pattern: "^0^", output: "", literal: "", is_literal: false },
    MetaTest { pattern: "^0$", output: "", literal: "0", is_literal: true },
    MetaTest { pattern: "$0^", output: "", literal: "", is_literal: false },
    MetaTest { pattern: "$0$", output: "", literal: "", is_literal: false },
    MetaTest { pattern: "^^0$$", output: "", literal: "", is_literal: false },
    MetaTest { pattern: "^$^$", output: "", literal: "", is_literal: false },
    MetaTest { pattern: "$$0^^", output: "", literal: "", is_literal: false },
    MetaTest { pattern: "a\\x{fffd}b", output: "", literal: "a", is_literal: false },
    MetaTest { pattern: "\\x{fffd}b", output: "", literal: "", is_literal: false },
    MetaTest { pattern: "\ufffd", output: "", literal: "", is_literal: false }
]

export function test_quote_meta(mutable t: &testing::T) {
    for tc in meta_tests {
        let quoted = quote_meta(tc.pattern)
        if quoted != tc.output {
            t.common.errorf("QuoteMeta(`%s`) = `%s`; want `%s`", tc.pattern, quoted, tc.output)
            continue
        }
        if tc.pattern != "" {
            let (mutable re, err) = compile(quoted)
            if err != nil {
                t.common.errorf("Unexpected error compiling QuoteMeta(`%s`): %v", tc.pattern, err)
                continue
            }
            let src = "abc" + tc.pattern + "def"
            let repl = "xyz"
            let replaced = re.replace_all_string(src, repl)
            let expected = "abcxyzdef"
            if replaced != expected {
                t.common.errorf("QuoteMeta(`%s`).Replace(`%s`,`%s`) = `%s`; want `%s`", tc.pattern, src, repl, replaced, expected)
            }
        }
    }
}

export function test_literal_prefix(mutable t: &testing::T) {
    for tc in meta_tests.extend(literal_prefix_tests) {
        let mutable re = must_compile(tc.pattern)
        let (str, complete) = re.literal_prefix()
        if complete != tc.is_literal {
            t.common.errorf("LiteralPrefix(`%s`) = %t; want %t", tc.pattern, complete, tc.is_literal)
        }
        if str != tc.literal {
            t.common.errorf("LiteralPrefix(`%s`) = `%s`; want `%s`", tc.pattern, str, tc.literal)
        }
    }
}

struct SubexpIndex {
    name: string,
    index: integer,
}

struct SubexpCase {
    input: string,
    num: integer,
    names: [string],
    indices: [SubexpIndex],
}

let empty_subexp_indices: [SubexpIndex] = [SubexpIndex { name: "", index: -1 }, SubexpIndex { name: "missing", index: -1 }]

let subexp_cases: [SubexpCase] = [SubexpCase { input: "", num: 0, names: nil, indices: empty_subexp_indices }, SubexpCase { input: ".*", num: 0, names: nil, indices: empty_subexp_indices }, SubexpCase { input: "abba", num: 0, names: nil, indices: empty_subexp_indices }, SubexpCase { input: "ab(b)a", num: 1, names: ["", ""], indices: empty_subexp_indices }, SubexpCase { input: "ab(.*)a", num: 1, names: ["", ""], indices: empty_subexp_indices }, SubexpCase { input: "(.*)ab(.*)a", num: 2, names: ["", "", ""], indices: empty_subexp_indices }, SubexpCase { input: "(.*)(ab)(.*)a", num: 3, names: ["", "", "", ""], indices: empty_subexp_indices }, SubexpCase { input: "(.*)((a)b)(.*)a", num: 4, names: ["", "", "", "", ""], indices: empty_subexp_indices }, SubexpCase { input: "(.*)(\\(ab)(.*)a", num: 3, names: ["", "", "", ""], indices: empty_subexp_indices }, SubexpCase { input: "(.*)(\\(a\\)b)(.*)a", num: 3, names: ["", "", "", ""], indices: empty_subexp_indices }, SubexpCase {
    input: "(?P<foo>.*)(?P<bar>(a)b)(?P<foo>.*)a",
    num: 4,
    names: ["", "foo", "bar", "", "foo"],
    indices: [SubexpIndex { name: "", index: -1 }, SubexpIndex { name: "missing", index: -1 }, SubexpIndex { name: "foo", index: 1 }, SubexpIndex { name: "bar", index: 2 }],
}]

export function test_subexp(mutable t: &testing::T) {
    for c in subexp_cases {
        let mutable re = must_compile(c.input)
        let n = re.num_subexp()
        if n != c.num {
            t.common.errorf("%q: NumSubexp = %d, want %d", c.input, n, c.num)
            continue
        }
        let names = re.subexp_names()
        if names.length() != 1 + n {
            t.common.errorf("%q: len(SubexpNames) = %d, want %d", c.input, names.length(), n)
            continue
        }
        if c.names != nil {
            {
                let mutable i = 0
                while i < 1 + n {
                    if names[i] != c.names[i] {
                        t.common.errorf("%q: SubexpNames[%d] = %q, want %q", c.input, i, names[i], c.names[i])
                    }
                    i += 1
                }
            }
        }
        for subexp in c.indices {
            let index = re.subexp_index(subexp.name)
            if index != subexp.index {
                t.common.errorf("%q: SubexpIndex(%q) = %d, want %d", c.input, subexp.name, index, subexp.index)
            }
        }
    }
}

let split_tests: [struct { s: string, r: string, n: integer, out: [string] }] = [struct { s: string, r: string, n: integer, out: [string] } {
    s: "foo:and:bar",
    r: ":",
    n: -1,
    out: ["foo", "and", "bar"],
}, struct { s: string, r: string, n: integer, out: [string] } { s: "foo:and:bar", r: ":", n: 1, out: ["foo:and:bar"] }, struct { s: string, r: string, n: integer, out: [string] } { s: "foo:and:bar", r: ":", n: 2, out: ["foo", "and:bar"] }, struct { s: string, r: string, n: integer, out: [string] } { s: "foo:and:bar", r: "foo", n: -1, out: ["", ":and:bar"] }, struct { s: string, r: string, n: integer, out: [string] } { s: "foo:and:bar", r: "bar", n: -1, out: ["foo:and:", ""] }, struct { s: string, r: string, n: integer, out: [string] } { s: "foo:and:bar", r: "baz", n: -1, out: ["foo:and:bar"] }, struct { s: string, r: string, n: integer, out: [string] } { s: "baabaab", r: "a", n: -1, out: ["b", "", "b", "", "b"] }, struct { s: string, r: string, n: integer, out: [string] } { s: "baabaab", r: "a*", n: -1, out: ["b", "b", "b"] }, struct { s: string, r: string, n: integer, out: [string] } { s: "baabaab", r: "ba*", n: -1, out: ["", "", "", ""] }, struct { s: string, r: string, n: integer, out: [string] } {
    s: "foobar",
    r: "f*b*",
    n: -1,
    out: ["", "o", "o", "a", "r"],
}, struct { s: string, r: string, n: integer, out: [string] } { s: "foobar", r: "f+.*b+", n: -1, out: ["", "ar"] }, struct { s: string, r: string, n: integer, out: [string] } {
    s: "foobooboar",
    r: "o{2}",
    n: -1,
    out: ["f", "b", "boar"],
}, struct { s: string, r: string, n: integer, out: [string] } {
    s: "a,b,c,d,e,f",
    r: ",",
    n: 3,
    out: ["a", "b", "c,d,e,f"],
}, struct { s: string, r: string, n: integer, out: [string] } { s: "a,b,c,d,e,f", r: ",", n: 0, out: nil }, struct { s: string, r: string, n: integer, out: [string] } { s: ",", r: ",", n: -1, out: ["", ""] }, struct { s: string, r: string, n: integer, out: [string] } { s: ",,,", r: ",", n: -1, out: ["", "", "", ""] }, struct { s: string, r: string, n: integer, out: [string] } { s: "", r: ",", n: -1, out: [""] }, struct { s: string, r: string, n: integer, out: [string] } { s: "", r: ".*", n: -1, out: [""] }, struct { s: string, r: string, n: integer, out: [string] } { s: "", r: ".+", n: -1, out: [""] }, struct { s: string, r: string, n: integer, out: [string] } { s: "", r: "", n: -1, out: [] }, struct { s: string, r: string, n: integer, out: [string] } {
    s: "foobar",
    r: "",
    n: -1,
    out: ["f", "o", "o", "b", "a", "r"],
}, struct { s: string, r: string, n: integer, out: [string] } {
    s: "abaabaccadaaae",
    r: "a*",
    n: 5,
    out: ["", "b", "b", "c", "cadaaae"],
}, struct { s: string, r: string, n: integer, out: [string] } { s: ":x:y:z:", r: ":", n: -1, out: ["", "x", "y", "z", ""] }]

export function test_split(mutable t: &testing::T) {
    for (i, test) in split_tests {
        let (mutable re, err) = compile(test.r)
        if err != nil {
            t.common.errorf("#%d: %q: compile error: %s", i, test.r, err.error())
            continue
        }
        let split = re.split(test.s, test.n)
        if not slices::equal(split, test.out) {
            t.common.errorf("#%d: %q: got %q; want %q", i, test.r, split, test.out)
        }
        if quote_meta(test.r) == test.r {
            let strsplit = strings::split_n(test.s, test.r, test.n)
            if not slices::equal(split, strsplit) {
                t.common.errorf("#%d: Split(%q, %q, %d): regexp vs strings mismatch\nregexp=%q\nstrings=%q", i, test.s, test.r, test.n, split, strsplit)
            }
        }
    }
}

// The following sequence of Match calls used to panic. See issue #12980.
export function test_parse_and_compile(mutable t: &testing::T) {
    let expr = "a$"
    let s = "a\nb"
    for (i, tc) in [struct { re_flags: syntax::Flags, exp_match: boolean } { re_flags: syntax::PERL | syntax::ONE_LINE, exp_match: false }, struct { re_flags: syntax::Flags, exp_match: boolean } { re_flags: syntax::PERL & ~(syntax::ONE_LINE as syntax::Flags), exp_match: true }] {
        let (mutable parsed, mutable err) = syntax::parse(expr, tc.re_flags)
        if err != nil {
            t.common.fatalf("%d: parse: %v", i, err)
        }
        let mutable re: &Regexp = nil
        (re, err) = compile(parsed.string())
        if err != nil {
            t.common.fatalf("%d: compile: %v", i, err)
        }
        {
            let match = re.match_string(s)
            if match != tc.exp_match {
                t.common.errorf("%d: %q.MatchString(%q)=%t; expected=%t", i, re, s, match, tc.exp_match)
            }
        }
    }
}

// Check that one-pass cutoff does trigger.
export function test_one_pass_cutoff(mutable t: &testing::T) {
    let (mutable re, mutable err) = syntax::parse("^x{1,1000}y{1,1000}$", syntax::PERL)
    if err != nil {
        t.common.fatalf("parse: %v", err)
    }
    let mutable p: &syntax::Prog = nil
    (p, err) = syntax::compile(re.simplify())
    if err != nil {
        t.common.fatalf("compile: %v", err)
    }
    if compile_one_pass(p) != nil {
        t.common.fatalf("makeOnePass succeeded; wanted nil")
    }
}

// Check that the same machine can be used with the standard matcher
// and then the backtracker when there are no captures.
export function test_switch_backtrack(t: &testing::T) {
    let mutable re = must_compile("a|b")
    let long = ([byte])::with_length(MAX_BACKTRACK_VECTOR + 1)
    re.match(long)
    re.match(long[..<1])
}

export function benchmark_find(mutable b: &testing::B) {
    b.stop_timer()
    let mutable re = must_compile("a+b+")
    let want_subs = "aaabb"
    let s = ("acbb" + want_subs + "dd") as [byte]
    b.start_timer()
    b.report_allocs()
    {
        let mutable i = 0
        while i < b.n {
            let subs = re.find(s)
            if subs as string != want_subs {
                b.common.fatalf("Find(%q) = %q; want %q", s, subs, want_subs)
            }
            i += 1
        }
    }
}

export function benchmark_find_all_no_matches(mutable b: &testing::B) {
    let mutable re = must_compile("a+b+")
    let s = "acddee" as [byte]
    b.report_allocs()
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            let all = re.find_all(s, -1)
            if all != nil {
                b.common.fatalf("FindAll(%q) = %q; want nil", s, all)
            }
            i += 1
        }
    }
}

export function benchmark_find_all_ten_matches(mutable b: &testing::B) {
    let mutable re = must_compile("a+b+")
    let s = bytes::repeat("acddeeabbax" as [byte], 10)
    b.report_allocs()
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            let all = re.find_all(s, -1)
            if all.length() != 10 {
                b.common.fatalf("FindAll(%q) = %q; want 10 matches", s, all)
            }
            i += 1
        }
    }
}

export function benchmark_find_string(mutable b: &testing::B) {
    b.stop_timer()
    let mutable re = must_compile("a+b+")
    let want_subs = "aaabb"
    let s = "acbb" + want_subs + "dd"
    b.start_timer()
    b.report_allocs()
    {
        let mutable i = 0
        while i < b.n {
            let subs = re.find_string(s)
            if subs != want_subs {
                b.common.fatalf("FindString(%q) = %q; want %q", s, subs, want_subs)
            }
            i += 1
        }
    }
}

export function benchmark_find_submatch(mutable b: &testing::B) {
    b.stop_timer()
    let mutable re = must_compile("a(a+b+)b")
    let want_subs = "aaabb"
    let s = ("acbb" + want_subs + "dd") as [byte]
    b.start_timer()
    b.report_allocs()
    {
        let mutable i = 0
        while i < b.n {
            let subs = re.find_submatch(s)
            if subs[0] as string != want_subs {
                b.common.fatalf("FindSubmatch(%q)[0] = %q; want %q", s, subs[0], want_subs)
            }
            if subs[1] as string != "aab" {
                b.common.fatalf("FindSubmatch(%q)[1] = %q; want %q", s, subs[1], "aab")
            }
            i += 1
        }
    }
}

export function benchmark_find_string_submatch(mutable b: &testing::B) {
    b.stop_timer()
    let mutable re = must_compile("a(a+b+)b")
    let want_subs = "aaabb"
    let s = "acbb" + want_subs + "dd"
    b.start_timer()
    b.report_allocs()
    {
        let mutable i = 0
        while i < b.n {
            let subs = re.find_string_submatch(s)
            if subs[0] != want_subs {
                b.common.fatalf("FindStringSubmatch(%q)[0] = %q; want %q", s, subs[0], want_subs)
            }
            if subs[1] != "aab" {
                b.common.fatalf("FindStringSubmatch(%q)[1] = %q; want %q", s, subs[1], "aab")
            }
            i += 1
        }
    }
}

export function benchmark_literal(mutable b: &testing::B) {
    let x = strings::repeat("x", 50) + "y"
    b.stop_timer()
    let mutable re = must_compile("y")
    b.start_timer()
    {
        let mutable i = 0
        while i < b.n {
            if not re.match_string(x) {
                b.common.fatalf("no match!")
            }
            i += 1
        }
    }
}

export function benchmark_not_literal(mutable b: &testing::B) {
    let x = strings::repeat("x", 50) + "y"
    b.stop_timer()
    let mutable re = must_compile(".y")
    b.start_timer()
    {
        let mutable i = 0
        while i < b.n {
            if not re.match_string(x) {
                b.common.fatalf("no match!")
            }
            i += 1
        }
    }
}

export function benchmark_match_class(mutable b: &testing::B) {
    b.stop_timer()
    let x = strings::repeat("xxxx", 20) + "w"
    let mutable re = must_compile("[abcdw]")
    b.start_timer()
    {
        let mutable i = 0
        while i < b.n {
            if not re.match_string(x) {
                b.common.fatalf("no match!")
            }
            i += 1
        }
    }
}

export function benchmark_match_class_in_range(mutable b: &testing::B) {
    b.stop_timer()
    let x = strings::repeat("bbbb", 20) + "c"
    let mutable re = must_compile("[ac]")
    b.start_timer()
    {
        let mutable i = 0
        while i < b.n {
            if not re.match_string(x) {
                b.common.fatalf("no match!")
            }
            i += 1
        }
    }
}

export function benchmark_replace_all(mutable b: &testing::B) {
    let x = "abcdefghijklmnopqrstuvwxyz"
    b.stop_timer()
    let mutable re = must_compile("[cjrw]")
    b.start_timer()
    {
        let mutable i = 0
        while i < b.n {
            re.replace_all_string(x, "")
            i += 1
        }
    }
}

export function benchmark_anchored_literal_short_non_match(mutable b: &testing::B) {
    b.stop_timer()
    let x = "abcdefghijklmnopqrstuvwxyz" as [byte]
    let mutable re = must_compile("^zbc(d|e)")
    b.start_timer()
    {
        let mutable i = 0
        while i < b.n {
            re.match(x)
            i += 1
        }
    }
}

export function benchmark_anchored_literal_long_non_match(mutable b: &testing::B) {
    b.stop_timer()
    let mutable x = "abcdefghijklmnopqrstuvwxyz" as [byte]
    {
        let mutable i = 0
        while i < 15 {
            x = x.extend(x)
            i += 1
        }
    }
    let mutable re = must_compile("^zbc(d|e)")
    b.start_timer()
    {
        let mutable i = 0
        while i < b.n {
            re.match(x)
            i += 1
        }
    }
}

export function benchmark_anchored_short_match(mutable b: &testing::B) {
    b.stop_timer()
    let x = "abcdefghijklmnopqrstuvwxyz" as [byte]
    let mutable re = must_compile("^.bc(d|e)")
    b.start_timer()
    {
        let mutable i = 0
        while i < b.n {
            re.match(x)
            i += 1
        }
    }
}

export function benchmark_anchored_long_match(mutable b: &testing::B) {
    b.stop_timer()
    let mutable x = "abcdefghijklmnopqrstuvwxyz" as [byte]
    {
        let mutable i = 0
        while i < 15 {
            x = x.extend(x)
            i += 1
        }
    }
    let mutable re = must_compile("^.bc(d|e)")
    b.start_timer()
    {
        let mutable i = 0
        while i < b.n {
            re.match(x)
            i += 1
        }
    }
}

export function benchmark_one_pass_short_a(mutable b: &testing::B) {
    b.stop_timer()
    let x = "abcddddddeeeededd" as [byte]
    let mutable re = must_compile("^.bc(d|e)*$")
    b.start_timer()
    {
        let mutable i = 0
        while i < b.n {
            re.match(x)
            i += 1
        }
    }
}

export function benchmark_not_one_pass_short_a(mutable b: &testing::B) {
    b.stop_timer()
    let x = "abcddddddeeeededd" as [byte]
    let mutable re = must_compile(".bc(d|e)*$")
    b.start_timer()
    {
        let mutable i = 0
        while i < b.n {
            re.match(x)
            i += 1
        }
    }
}

export function benchmark_one_pass_short_b(mutable b: &testing::B) {
    b.stop_timer()
    let x = "abcddddddeeeededd" as [byte]
    let mutable re = must_compile("^.bc(?:d|e)*$")
    b.start_timer()
    {
        let mutable i = 0
        while i < b.n {
            re.match(x)
            i += 1
        }
    }
}

export function benchmark_not_one_pass_short_b(mutable b: &testing::B) {
    b.stop_timer()
    let x = "abcddddddeeeededd" as [byte]
    let mutable re = must_compile(".bc(?:d|e)*$")
    b.start_timer()
    {
        let mutable i = 0
        while i < b.n {
            re.match(x)
            i += 1
        }
    }
}

export function benchmark_one_pass_long_prefix(mutable b: &testing::B) {
    b.stop_timer()
    let x = "abcdefghijklmnopqrstuvwxyz" as [byte]
    let mutable re = must_compile("^abcdefghijklmnopqrstuvwxyz.*$")
    b.start_timer()
    {
        let mutable i = 0
        while i < b.n {
            re.match(x)
            i += 1
        }
    }
}

export function benchmark_one_pass_long_not_prefix(mutable b: &testing::B) {
    b.stop_timer()
    let x = "abcdefghijklmnopqrstuvwxyz" as [byte]
    let mutable re = must_compile("^.bcdefghijklmnopqrstuvwxyz.*$")
    b.start_timer()
    {
        let mutable i = 0
        while i < b.n {
            re.match(x)
            i += 1
        }
    }
}

export function benchmark_match_parallel_shared(mutable b: &testing::B) {
    let x = "this is a long line that contains foo bar baz" as [byte]
    let mutable re = must_compile("foo (ba+r)? baz")
    b.reset_timer()
    b.run_parallel(function(mutable pb: &testing::PB) {
        while pb.next() {
            re.match(x)
        }
    })
}

export function benchmark_match_parallel_copied(mutable b: &testing::B) {
    let x = "this is a long line that contains foo bar baz" as [byte]
    let mutable re = must_compile("foo (ba+r)? baz")
    b.reset_timer()
    b.run_parallel(function(mutable pb: &testing::PB) {
        let mutable re = re.copy()
        while pb.next() {
            re.match(x)
        }
    })
}

let mutable sink: string = ""

export function benchmark_quote_meta_all(mutable b: &testing::B) {
    let mutable specials = ([byte])::with_length(0)
    {
        let mutable i = 0 as byte
        while i < utf8::RUNE_SELF {
            if special(i) {
                specials = specials.appending(i)
            }
            i += 1
        }
    }
    let s = specials as string
    b.set_bytes(s.length() as int64)
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            sink = quote_meta(s)
            i += 1
        }
    }
}

export function benchmark_quote_meta_none(mutable b: &testing::B) {
    let s = "abcdefghijklmnopqrstuvwxyz"
    b.set_bytes(s.length() as int64)
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            sink = quote_meta(s)
            i += 1
        }
    }
}

let compile_bench_data: [struct { name: string, re: string }] = [struct { name: string, re: string } { name: "Onepass", re: "^a.[l-nA-Cg-j]?e$" }, struct { name: string, re: string } { name: "Medium", re: "^((a|b|[d-z0-9])*(日){4,5}.)+$" }, struct { name: string, re: string } { name: "Hard", re: strings::repeat("((abc)*|", 50) + strings::repeat(")", 50) }]

export function benchmark_compile(mutable b: &testing::B) {
    for data in compile_bench_data {
        b.run(data.name, function(mutable b: &testing::B) {
            b.report_allocs()
            {
                let mutable i = 0
                while i < b.n {
                    {
                        let (_, err) = compile(data.re)
                        if err != nil {
                            b.common.fatal(err)
                        }
                    }
                    i += 1
                }
            }
        })
    }
}

export function test_deep_equal(mutable t: &testing::T) {
    let mutable re1 = must_compile("a.*b.*c.*d")
    let mutable re2 = must_compile("a.*b.*c.*d")
    if not reflect::deep_equal(re1, re2) {
        t.common.errorf("DeepEqual(re1, re2) = false, want true")
    }
    re1.match_string("abcdefghijklmn")
    if not reflect::deep_equal(re1, re2) {
        t.common.errorf("DeepEqual(re1, re2) = false, want true")
    }
    re2.match_string("abcdefghijklmn")
    if not reflect::deep_equal(re1, re2) {
        t.common.errorf("DeepEqual(re1, re2) = false, want true")
    }
    re2.match_string(strings::repeat("abcdefghijklmn", 100))
    if not reflect::deep_equal(re1, re2) {
        t.common.errorf("DeepEqual(re1, re2) = false, want true")
    }
}

let min_input_len_tests: [struct { export regexp: string, min: integer }] = [
    struct { export regexp: string, min: integer } { regexp: "", min: 0 },
    struct { export regexp: string, min: integer } { regexp: "a", min: 1 },
    struct { export regexp: string, min: integer } { regexp: "aa", min: 2 },
    struct { export regexp: string, min: integer } { regexp: "(aa)a", min: 3 },
    struct { export regexp: string, min: integer } { regexp: "(?:aa)a", min: 3 },
    struct { export regexp: string, min: integer } { regexp: "a?a", min: 1 },
    struct { export regexp: string, min: integer } { regexp: "(aaa)|(aa)", min: 2 },
    struct { export regexp: string, min: integer } { regexp: "(aa)+a", min: 3 },
    struct { export regexp: string, min: integer } { regexp: "(aa)*a", min: 1 },
    struct { export regexp: string, min: integer } { regexp: "(aa){3,5}", min: 6 },
    struct { export regexp: string, min: integer } { regexp: "[a-z]", min: 1 },
    struct { export regexp: string, min: integer } { regexp: "日", min: 3 }
]

export function test_min_input_len(mutable t: &testing::T) {
    for tt in min_input_len_tests {
        let (re, _) = syntax::parse(tt.regexp, syntax::PERL)
        let m = min_input_len(re)
        if m != tt.min {
            t.common.errorf("regexp %#q has minInputLen %d, should be %d", tt.regexp, m, tt.min)
        }
    }
}

export function test_unmarshal_text(mutable t: &testing::T) {
    let mutable unmarshaled = &Regexp {}
    for i in 0..<good_re.length() {
        let mutable re = compile_test(t, good_re[i], "")
        let (marshaled, mutable err) = re.marshal_text()
        if err != nil {
            t.common.errorf("regexp %#q failed to marshal: %s", re, err)
            continue
        }
        {
            let err = unmarshaled.unmarshal_text(marshaled)
            if err != nil {
                t.common.errorf("regexp %#q failed to unmarshal: %s", re, err)
                continue
            }
        }
        if unmarshaled.string() != good_re[i] {
            t.common.errorf("UnmarshalText returned unexpected value: %s", unmarshaled.string())
        }
        let buf = ([byte])::with_length_and_capacity(4, 32)
        let mutable marshal_append: [byte] = nil
        (marshal_append, err) = re.append_text(buf)
        if err != nil {
            t.common.errorf("regexp %#q failed to marshal: %s", re, err)
            continue
        }
        marshal_append = marshal_append[4..]
        {
            let err = unmarshaled.unmarshal_text(marshal_append)
            if err != nil {
                t.common.errorf("regexp %#q failed to unmarshal: %s", re, err)
                continue
            }
        }
        if unmarshaled.string() != good_re[i] {
            t.common.errorf("UnmarshalText returned unexpected value: %s", unmarshaled.string())
        }
    }
    t.run("invalid pattern", function(mutable t: &testing::T) {
        let mutable re = &Regexp {}
        let err = re.unmarshal_text("\\" as [byte])
        if err == nil {
            t.common.error("unexpected success")
        }
    })
}
