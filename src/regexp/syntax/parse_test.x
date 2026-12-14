// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/regexp/syntax/parse_test.go
module syntax

import fmt
import strings
import testing
import unicode

struct ParseTest {
    export regexp: string,
    export dump: string,
}

let parse_tests: [ParseTest] = [ParseTest { regexp: "a", dump: "lit{a}" }, ParseTest { regexp: "a.", dump: "cat{lit{a}dot{}}" }, ParseTest { regexp: "a.b", dump: "cat{lit{a}dot{}lit{b}}" }, ParseTest { regexp: "ab", dump: "str{ab}" }, ParseTest { regexp: "a.b.c", dump: "cat{lit{a}dot{}lit{b}dot{}lit{c}}" }, ParseTest { regexp: "abc", dump: "str{abc}" }, ParseTest { regexp: "a|^", dump: "alt{lit{a}bol{}}" }, ParseTest { regexp: "a|b", dump: "cc{0x61-0x62}" }, ParseTest { regexp: "(a)", dump: "cap{lit{a}}" }, ParseTest { regexp: "(a)|b", dump: "alt{cap{lit{a}}lit{b}}" }, ParseTest { regexp: "a*", dump: "star{lit{a}}" }, ParseTest { regexp: "a+", dump: "plus{lit{a}}" }, ParseTest { regexp: "a?", dump: "que{lit{a}}" }, ParseTest { regexp: "a{2}", dump: "rep{2,2 lit{a}}" }, ParseTest { regexp: "a{2,3}", dump: "rep{2,3 lit{a}}" }, ParseTest { regexp: "a{2,}", dump: "rep{2,-1 lit{a}}" }, ParseTest { regexp: "a*?", dump: "nstar{lit{a}}" }, ParseTest { regexp: "a+?", dump: "nplus{lit{a}}" }, ParseTest { regexp: "a??", dump: "nque{lit{a}}" }, ParseTest { regexp: "a{2}?", dump: "nrep{2,2 lit{a}}" }, ParseTest { regexp: "a{2,3}?", dump: "nrep{2,3 lit{a}}" }, ParseTest { regexp: "a{2,}?", dump: "nrep{2,-1 lit{a}}" }, ParseTest { regexp: "x{1001", dump: "str{x{1001}" }, ParseTest { regexp: "x{9876543210", dump: "str{x{9876543210}" }, ParseTest { regexp: "x{9876543210,", dump: "str{x{9876543210,}" }, ParseTest { regexp: "x{2,1", dump: "str{x{2,1}" }, ParseTest { regexp: "x{1,9876543210", dump: "str{x{1,9876543210}" }, ParseTest { regexp: "", dump: "emp{}" }, ParseTest { regexp: "|", dump: "emp{}" }, ParseTest { regexp: "|x|", dump: "alt{emp{}lit{x}emp{}}" }, ParseTest { regexp: ".", dump: "dot{}" }, ParseTest { regexp: "^", dump: "bol{}" }, ParseTest { regexp: "$", dump: "eol{}" }, ParseTest { regexp: "\\|", dump: "lit{|}" }, ParseTest { regexp: "\\(", dump: "lit{(}" }, ParseTest { regexp: "\\)", dump: "lit{)}" }, ParseTest { regexp: "\\*", dump: "lit{*}" }, ParseTest { regexp: "\\+", dump: "lit{+}" }, ParseTest { regexp: "\\?", dump: "lit{?}" }, ParseTest { regexp: "{", dump: "lit{{}" }, ParseTest { regexp: "}", dump: "lit{}}" }, ParseTest { regexp: "\\.", dump: "lit{.}" }, ParseTest { regexp: "\\^", dump: "lit{^}" }, ParseTest { regexp: "\\$", dump: "lit{$}" }, ParseTest { regexp: "\\\\", dump: "lit{\\}" }, ParseTest { regexp: "[ace]", dump: "cc{0x61 0x63 0x65}" }, ParseTest { regexp: "[abc]", dump: "cc{0x61-0x63}" }, ParseTest { regexp: "[a-z]", dump: "cc{0x61-0x7a}" }, ParseTest { regexp: "[a]", dump: "lit{a}" }, ParseTest { regexp: "\\-", dump: "lit{-}" }, ParseTest { regexp: "-", dump: "lit{-}" }, ParseTest { regexp: "\\_", dump: "lit{_}" }, ParseTest { regexp: "abc", dump: "str{abc}" }, ParseTest { regexp: "abc|def", dump: "alt{str{abc}str{def}}" }, ParseTest { regexp: "abc|def|ghi", dump: "alt{str{abc}str{def}str{ghi}}" }, ParseTest { regexp: "[[:lower:]]", dump: "cc{0x61-0x7a}" }, ParseTest { regexp: "[a-z]", dump: "cc{0x61-0x7a}" }, ParseTest { regexp: "[^[:lower:]]", dump: "cc{0x0-0x60 0x7b-0x10ffff}" }, ParseTest { regexp: "[[:^lower:]]", dump: "cc{0x0-0x60 0x7b-0x10ffff}" }, ParseTest { regexp: "(?i)[[:lower:]]", dump: "cc{0x41-0x5a 0x61-0x7a 0x17f 0x212a}" }, ParseTest { regexp: "(?i)[a-z]", dump: "cc{0x41-0x5a 0x61-0x7a 0x17f 0x212a}" }, ParseTest { regexp: "(?i)[^[:lower:]]", dump: "cc{0x0-0x40 0x5b-0x60 0x7b-0x17e 0x180-0x2129 0x212b-0x10ffff}" }, ParseTest { regexp: "(?i)[[:^lower:]]", dump: "cc{0x0-0x40 0x5b-0x60 0x7b-0x17e 0x180-0x2129 0x212b-0x10ffff}" }, ParseTest { regexp: "\\d", dump: "cc{0x30-0x39}" }, ParseTest { regexp: "\\D", dump: "cc{0x0-0x2f 0x3a-0x10ffff}" }, ParseTest { regexp: "\\s", dump: "cc{0x9-0xa 0xc-0xd 0x20}" }, ParseTest { regexp: "\\S", dump: "cc{0x0-0x8 0xb 0xe-0x1f 0x21-0x10ffff}" }, ParseTest { regexp: "\\w", dump: "cc{0x30-0x39 0x41-0x5a 0x5f 0x61-0x7a}" }, ParseTest { regexp: "\\W", dump: "cc{0x0-0x2f 0x3a-0x40 0x5b-0x5e 0x60 0x7b-0x10ffff}" }, ParseTest { regexp: "(?i)\\w", dump: "cc{0x30-0x39 0x41-0x5a 0x5f 0x61-0x7a 0x17f 0x212a}" }, ParseTest { regexp: "(?i)\\W", dump: "cc{0x0-0x2f 0x3a-0x40 0x5b-0x5e 0x60 0x7b-0x17e 0x180-0x2129 0x212b-0x10ffff}" }, ParseTest { regexp: "[^\\\\]", dump: "cc{0x0-0x5b 0x5d-0x10ffff}" }, ParseTest { regexp: "\\p{Braille}", dump: "cc{0x2800-0x28ff}" }, ParseTest { regexp: "\\P{Braille}", dump: "cc{0x0-0x27ff 0x2900-0x10ffff}" }, ParseTest { regexp: "\\p{^Braille}", dump: "cc{0x0-0x27ff 0x2900-0x10ffff}" }, ParseTest { regexp: "\\P{^Braille}", dump: "cc{0x2800-0x28ff}" }, ParseTest { regexp: "\\pZ", dump: "cc{0x20 0xa0 0x1680 0x2000-0x200a 0x2028-0x2029 0x202f 0x205f 0x3000}" }, ParseTest { regexp: "[\\p{Braille}]", dump: "cc{0x2800-0x28ff}" }, ParseTest { regexp: "[\\P{Braille}]", dump: "cc{0x0-0x27ff 0x2900-0x10ffff}" }, ParseTest { regexp: "[\\p{^Braille}]", dump: "cc{0x0-0x27ff 0x2900-0x10ffff}" }, ParseTest { regexp: "[\\P{^Braille}]", dump: "cc{0x2800-0x28ff}" }, ParseTest { regexp: "[\\pZ]", dump: "cc{0x20 0xa0 0x1680 0x2000-0x200a 0x2028-0x2029 0x202f 0x205f 0x3000}" }, ParseTest { regexp: "\\p{Lu}", dump: mk_char_class(unicode::is_upper) }, ParseTest { regexp: "\\p{Uppercase_Letter}", dump: mk_char_class(unicode::is_upper) }, ParseTest { regexp: "\\p{upper case-let ter}", dump: mk_char_class(unicode::is_upper) }, ParseTest { regexp: "\\p{__upper case-let ter}", dump: mk_char_class(unicode::is_upper) }, ParseTest { regexp: "\\p{Canadian_Aboriginal}", dump: mk_char_class(function(r: character) -> boolean {
    return unicode::in(r, unicode::canadian_aboriginal)
}) }, ParseTest { regexp: "[\\p{Lu}]", dump: mk_char_class(unicode::is_upper) }, ParseTest { regexp: "(?i)[\\p{Lu}]", dump: mk_char_class(is_upper_fold) }, ParseTest { regexp: "\\p{Any}", dump: "dot{}" }, ParseTest { regexp: "\\p{^Any}", dump: "cc{}" }, ParseTest { regexp: "(?i)\\p{ascii}", dump: "cc{0x0-0x7f 0x17f 0x212a}" }, ParseTest { regexp: "\\p{Assigned}", dump: mk_char_class(function(r: character) -> boolean {
    return not unicode::in(r, unicode::cn)
}) }, ParseTest { regexp: "\\p{^Assigned}", dump: mk_char_class(function(r: character) -> boolean {
    return unicode::in(r, unicode::cn)
}) }, ParseTest { regexp: "[\\012-\\234]\\141", dump: "cat{cc{0xa-0x9c}lit{a}}" }, ParseTest { regexp: "[\\x{41}-\\x7a]\\x61", dump: "cat{cc{0x41-0x7a}lit{a}}" }, ParseTest { regexp: "a{,2}", dump: "str{a{,2}}" }, ParseTest { regexp: "\\.\\^\\$\\\\", dump: "str{.^$\\}" }, ParseTest { regexp: "[a-zABC]", dump: "cc{0x41-0x43 0x61-0x7a}" }, ParseTest { regexp: "[^a]", dump: "cc{0x0-0x60 0x62-0x10ffff}" }, ParseTest { regexp: "[α-ε☺]", dump: "cc{0x3b1-0x3b5 0x263a}" }, ParseTest { regexp: "a*{", dump: "cat{star{lit{a}}lit{{}}" }, ParseTest { regexp: "(?:ab)*", dump: "star{str{ab}}" }, ParseTest { regexp: "(ab)*", dump: "star{cap{str{ab}}}" }, ParseTest { regexp: "ab|cd", dump: "alt{str{ab}str{cd}}" }, ParseTest { regexp: "a(b|c)d", dump: "cat{lit{a}cap{cc{0x62-0x63}}lit{d}}" }, ParseTest { regexp: "(?:a)", dump: "lit{a}" }, ParseTest { regexp: "(?:ab)(?:cd)", dump: "str{abcd}" }, ParseTest { regexp: "(?:a+b+)(?:c+d+)", dump: "cat{plus{lit{a}}plus{lit{b}}plus{lit{c}}plus{lit{d}}}" }, ParseTest { regexp: "(?:a+|b+)|(?:c+|d+)", dump: "alt{plus{lit{a}}plus{lit{b}}plus{lit{c}}plus{lit{d}}}" }, ParseTest { regexp: "(?:a|b)|(?:c|d)", dump: "cc{0x61-0x64}" }, ParseTest { regexp: "a|.", dump: "dot{}" }, ParseTest { regexp: ".|a", dump: "dot{}" }, ParseTest { regexp: "(?:[abc]|A|Z|hello|world)", dump: "alt{cc{0x41 0x5a 0x61-0x63}str{hello}str{world}}" }, ParseTest { regexp: "(?:[abc]|A|Z)", dump: "cc{0x41 0x5a 0x61-0x63}" }, ParseTest { regexp: "\\Q+|*?{[\\E", dump: "str{+|*?{[}" }, ParseTest { regexp: "\\Q+\\E+", dump: "plus{lit{+}}" }, ParseTest { regexp: "\\Qab\\E+", dump: "cat{lit{a}plus{lit{b}}}" }, ParseTest { regexp: "\\Q\\\\E", dump: "lit{\\}" }, ParseTest { regexp: "\\Q\\\\\\E", dump: "str{\\\\}" }, ParseTest { regexp: "(?m)^", dump: "bol{}" }, ParseTest { regexp: "(?m)$", dump: "eol{}" }, ParseTest { regexp: "(?-m)^", dump: "bot{}" }, ParseTest { regexp: "(?-m)$", dump: "eot{}" }, ParseTest { regexp: "(?m)\\A", dump: "bot{}" }, ParseTest { regexp: "(?m)\\z", dump: "eot{\\z}" }, ParseTest { regexp: "(?-m)\\A", dump: "bot{}" }, ParseTest { regexp: "(?-m)\\z", dump: "eot{\\z}" }, ParseTest { regexp: "(?P<name>a)", dump: "cap{name:lit{a}}" }, ParseTest { regexp: "(?<name>a)", dump: "cap{name:lit{a}}" }, ParseTest { regexp: "[Aa]", dump: "litfold{A}" }, ParseTest { regexp: "[\\x{100}\\x{101}]", dump: "litfold{Ā}" }, ParseTest { regexp: "[Δδ]", dump: "litfold{Δ}" }, ParseTest { regexp: "abcde", dump: "str{abcde}" }, ParseTest { regexp: "[Aa][Bb]cd", dump: "cat{strfold{AB}str{cd}}" }, ParseTest { regexp: "abc|abd|aef|bcx|bcy", dump: "alt{cat{lit{a}alt{cat{lit{b}cc{0x63-0x64}}str{ef}}}cat{str{bc}cc{0x78-0x79}}}" }, ParseTest { regexp: "ax+y|ax+z|ay+w", dump: "cat{lit{a}alt{cat{plus{lit{x}}lit{y}}cat{plus{lit{x}}lit{z}}cat{plus{lit{y}}lit{w}}}}" }, ParseTest { regexp: "(?:.)", dump: "dot{}" }, ParseTest { regexp: "(?:x|(?:xa))", dump: "cat{lit{x}alt{emp{}lit{a}}}" }, ParseTest { regexp: "(?:.|(?:.a))", dump: "cat{dot{}alt{emp{}lit{a}}}" }, ParseTest { regexp: "(?:A(?:A|a))", dump: "cat{lit{A}litfold{A}}" }, ParseTest { regexp: "(?:A|a)", dump: "litfold{A}" }, ParseTest { regexp: "A|(?:A|a)", dump: "litfold{A}" }, ParseTest { regexp: "(?s).", dump: "dot{}" }, ParseTest { regexp: "(?-s).", dump: "dnl{}" }, ParseTest { regexp: "(?:(?:^).)", dump: "cat{bol{}dot{}}" }, ParseTest { regexp: "(?-s)(?:(?:^).)", dump: "cat{bol{}dnl{}}" }, ParseTest { regexp: "[\\s\\S]a", dump: "cat{cc{0x0-0x10ffff}lit{a}}" }, ParseTest { regexp: "abc|abd", dump: "cat{str{ab}cc{0x63-0x64}}" }, ParseTest { regexp: "a(?:b)c|abd", dump: "cat{str{ab}cc{0x63-0x64}}" }, ParseTest { regexp: "abc|abd|aef|bcx|bcy", dump: "alt{cat{lit{a}alt{cat{lit{b}cc{0x63-0x64}}str{ef}}}" + "cat{str{bc}cc{0x78-0x79}}}" }, ParseTest { regexp: "abc|x|abd", dump: "alt{str{abc}lit{x}str{abd}}" }, ParseTest { regexp: "(?i)abc|ABD", dump: "cat{strfold{AB}cc{0x43-0x44 0x63-0x64}}" }, ParseTest { regexp: "[ab]c|[ab]d", dump: "cat{cc{0x61-0x62}cc{0x63-0x64}}" }, ParseTest { regexp: ".c|.d", dump: "cat{dot{}cc{0x63-0x64}}" }, ParseTest { regexp: "x{2}|x{2}[0-9]", dump: "cat{rep{2,2 lit{x}}alt{emp{}cc{0x30-0x39}}}" }, ParseTest { regexp: "x{2}y|x{2}[0-9]y", dump: "cat{rep{2,2 lit{x}}alt{lit{y}cat{cc{0x30-0x39}lit{y}}}}" }, ParseTest { regexp: "a.*?c|a.*?b", dump: "cat{lit{a}alt{cat{nstar{dot{}}lit{c}}cat{nstar{dot{}}lit{b}}}}" }, ParseTest { regexp: "((((((((((x{2}){2}){2}){2}){2}){2}){2}){2}){2}))", dump: "" }, ParseTest { regexp: "((((((((((x{1}){2}){2}){2}){2}){2}){2}){2}){2}){2})", dump: "" }, ParseTest { regexp: strings::repeat("(", 999) + strings::repeat(")", 999), dump: "" }, ParseTest { regexp: strings::repeat("(?:", 999) + strings::repeat(")*", 999), dump: "" }, ParseTest { regexp: "(" + strings::repeat("|", 12345) + ")", dump: "" }]

const TEST_FLAGS = MATCH_NL | PERL_X | UNICODE_GROUPS

export function test_parse_simple(t: &testing::T) {
    test_parse_dump(t, parse_tests, TEST_FLAGS)
}

let foldcase_tests: [ParseTest] = [
    ParseTest { regexp: "AbCdE", dump: "strfold{ABCDE}" },
    ParseTest { regexp: "[Aa]", dump: "litfold{A}" },
    ParseTest { regexp: "a", dump: "litfold{A}" },
    ParseTest { regexp: "A[F-g]", dump: "cat{litfold{A}cc{0x41-0x7a 0x17f 0x212a}}" },
    ParseTest { regexp: "[[:upper:]]", dump: "cc{0x41-0x5a 0x61-0x7a 0x17f 0x212a}" },
    ParseTest { regexp: "[[:lower:]]", dump: "cc{0x41-0x5a 0x61-0x7a 0x17f 0x212a}" }
]

export function test_parse_fold_case(t: &testing::T) {
    test_parse_dump(t, foldcase_tests, FOLD_CASE)
}

let literal_tests: [ParseTest] = [ParseTest { regexp: "(|)^$.[*+?]{5,10},\\", dump: "str{(|)^$.[*+?]{5,10},\\}" }]

export function test_parse_literal(t: &testing::T) {
    test_parse_dump(t, literal_tests, LITERAL)
}

let matchnl_tests: [ParseTest] = [ParseTest { regexp: ".", dump: "dot{}" }, ParseTest { regexp: "\n", dump: "lit{\n}" }, ParseTest { regexp: "[^a]", dump: "cc{0x0-0x60 0x62-0x10ffff}" }, ParseTest { regexp: "[a\\n]", dump: "cc{0xa 0x61}" }]

export function test_parse_match_nl(t: &testing::T) {
    test_parse_dump(t, matchnl_tests, MATCH_NL)
}

let nomatchnl_tests: [ParseTest] = [ParseTest { regexp: ".", dump: "dnl{}" }, ParseTest { regexp: "\n", dump: "lit{\n}" }, ParseTest { regexp: "[^a]", dump: "cc{0x0-0x9 0xb-0x60 0x62-0x10ffff}" }, ParseTest { regexp: "[a\\n]", dump: "cc{0xa 0x61}" }]

export function test_parse_no_match_nl(t: &testing::T) {
    test_parse_dump(t, nomatchnl_tests, 0)
}

// Test Parse -> Dump.
function test_parse_dump(mutable t: &testing::T, tests: [ParseTest], flags: Flags) {
    for tt in tests {
        let (re, err) = parse(tt.regexp, flags)
        if err != nil {
            t.common.errorf("Parse(%#q): %v", tt.regexp, err)
            continue
        }
        if tt.dump == "" {
            continue
        }
        let d = dump(re)
        if d != tt.dump {
            t.common.errorf("Parse(%#q).Dump() = %#q want %#q", tt.regexp, d, tt.dump)
        }
    }
}

// dump prints a string representation of the regexp showing
// the structure explicitly.
function dump(re: &Regexp) -> string {
    let mutable b = strings::Builder {}
    dump_regexp(&b, re)
    return b.string()
}

let op_names = [
    "", "no", "emp", "lit", "cc", "dnl", "dot", "bol", "eol", "bot", "eot", "wb", "nwb", "cap",
    "star", "plus", "que", "rep", "cat", "alt"
]

// dump_regexp writes an encoding of the syntax tree for the regexp re to b.
// It is used during testing to distinguish between parses that might print
// the same using re's String method.
function dump_regexp(mutable b: &strings::Builder, re: &Regexp) {
    if re.op as integer >= op_names.length() or op_names[re.op] == "" {
        fmt::fprintf(b, "op%d", re.op)
    } else {
        when re.op is {
            OP_STAR | OP_PLUS | OP_QUEST | OP_REPEAT => {
                if re.flags & NON_GREEDY != 0 {
                    b.write_byte('n')
                }
                b.write_string(op_names[re.op])
            }
            OP_LITERAL => {
                if re.rune.length() > 1 {
                    b.write_string("str")
                } else {
                    b.write_string("lit")
                }
                if re.flags & FOLD_CASE != 0 {
                    for r in re.rune {
                        if unicode::simple_fold(r) != r {
                            b.write_string("fold")
                            break
                        }
                    }
                }
            }
            _ => {
                b.write_string(op_names[re.op])
            }
        }
    }
    b.write_byte('{')
    when re.op is {
        OP_END_TEXT => {
            if re.flags & WAS_DOLLAR == 0 {
                b.write_string("\\z")
            }
        }
        OP_LITERAL => {
            for r in re.rune {
                b.write_rune(r)
            }
        }
        OP_CONCAT | OP_ALTERNATE => {
            for sub in re.sub {
                dump_regexp(b, sub)
            }
        }
        OP_STAR | OP_PLUS | OP_QUEST => {
            dump_regexp(b, re.sub[0])
        }
        OP_REPEAT => {
            fmt::fprintf(b, "%d,%d ", re.min, re.max)
            dump_regexp(b, re.sub[0])
        }
        OP_CAPTURE => {
            if re.name != "" {
                b.write_string(re.name)
                b.write_byte(':')
            }
            dump_regexp(b, re.sub[0])
        }
        OP_CHAR_CLASS => {
            let mutable sep = ""
            {
                let mutable i = 0
                while i < re.rune.length() {
                    b.write_string(sep)
                    sep = " "
                    let lo = re.rune[i]
                    let hi = re.rune[i + 1]
                    if lo == hi {
                        fmt::fprintf(b, "%#x", lo)
                    } else {
                        fmt::fprintf(b, "%#x-%#x", lo, hi)
                    }
                    i += 2
                }
            }
        }
    }
    b.write_byte('}')
}

function mk_char_class(f: (character) -> boolean) -> string {
    let mutable re = &Regexp { op: OP_CHAR_CLASS }
    let mutable lo = (-1) as character
    {
        let mutable i = 0 as character
        while i <= unicode::MAX_RUNE {
            if f(i) {
                if lo < 0 {
                    lo = i
                }
            } else {
                if lo >= 0 {
                    re.rune = re.rune.appending_all([lo, i - 1])
                    lo = -1
                }
            }
            i += 1
        }
    }
    if lo >= 0 {
        re.rune = re.rune.appending_all([lo, unicode::MAX_RUNE])
    }
    return dump(re)
}

function is_upper_fold(r: character) -> boolean {
    if unicode::is_upper(r) {
        return true
    }
    let mutable c = unicode::simple_fold(r)
    while c != r {
        if unicode::is_upper(c) {
            return true
        }
        c = unicode::simple_fold(c)
    }
    return false
}

export function test_fold_constants(mutable t: &testing::T) {
    let mutable last = (-1) as character
    {
        let mutable i = 0 as character
        while i <= unicode::MAX_RUNE {
            if unicode::simple_fold(i) == i {
                i += 1
                continue
            }
            if last == -1 and MIN_FOLD != i {
                t.common.errorf("minFold=%#U should be %#U", MIN_FOLD, i)
            }
            last = i
            i += 1
        }
    }
    if MAX_FOLD != last {
        t.common.errorf("maxFold=%#U should be %#U", MAX_FOLD, last)
    }
}

export function test_append_range_collapse(mutable t: &testing::T) {
    let mutable r: [character] = nil
    {
        let mutable i = 'A' as character
        while i <= 'Z' {
            r = append_range(r, i, i)
            r = append_range(r, i + 'a' - 'A', i + 'a' - 'A')
            i += 1
        }
    }
    if r as string != "AZaz" {
        t.common.errorf("appendRange interlaced A-Z a-z = %s, want AZaz", r as string)
    }
}

let invalid_regexps = [
    "(", ")", "(a", "a)", "(a))", "(a|b|", "a|b|)", "(a|b|))", "(a|b", "a|b)", "(a|b))",
    "[a-z", "([a-z)", "[a-z)", "([a-z]))", "x{1001}", "x{9876543210}", "x{2,1}",
    "x{1,9876543210}", "\xff", "[\xff]", "[\\\xff]", "\\\xff", "(?P<name>a", "(?P<name>",
    "(?P<name", "(?P<x y>a)", "(?P<>a)", "(?<name>a", "(?<name>", "(?<name", "(?<x y>a)",
    "(?<>a)", "[a-Z]", "(?i)[a-Z]", "\\Q\\E*", "a{100000}", "a{100000,}",
    "((((((((((x{2}){2}){2}){2}){2}){2}){2}){2}){2}){2})",
    strings::repeat("(", 1000) + strings::repeat(")", 1000),
    strings::repeat("(?:", 1000) + strings::repeat(")*", 1000),
    "(" + strings::repeat("(xx?)", 1000) + "){1000}", strings::repeat("(xx?){1000}", 1000),
    strings::repeat("\\pL", 27000)
]

let only_perl = [
    "[a-b-c]", "\\Qabc\\E", "\\Q*+?{[\\E", "\\Q\\\\E", "\\Q\\\\\\E", "\\Q\\\\\\\\E",
    "\\Q\\\\\\\\\\E", "(?:a)", "(?P<name>a)"
]

let only_posix = ["a++", "a**", "a?*", "a+*", "a{1}*", ".{1}{2}.{3}"]

export function test_parse_invalid_regexps(mutable t: &testing::T) {
    for regexp in invalid_regexps {
        {
            let (re, err) = parse(regexp, PERL)
            if err == nil {
                t.common.errorf("Parse(%#q, Perl) = %s, should have failed", regexp, dump(re))
            }
        }
        {
            let (re, err) = parse(regexp, POSIX)
            if err == nil {
                t.common.errorf("Parse(%#q, POSIX) = %s, should have failed", regexp, dump(re))
            }
        }
    }
    for regexp in only_perl {
        {
            let (_, err) = parse(regexp, PERL)
            if err != nil {
                t.common.errorf("Parse(%#q, Perl): %v", regexp, err)
            }
        }
        {
            let (re, err) = parse(regexp, POSIX)
            if err == nil {
                t.common.errorf("Parse(%#q, POSIX) = %s, should have failed", regexp, dump(re))
            }
        }
    }
    for regexp in only_posix {
        {
            let (re, err) = parse(regexp, PERL)
            if err == nil {
                t.common.errorf("Parse(%#q, Perl) = %s, should have failed", regexp, dump(re))
            }
        }
        {
            let (_, err) = parse(regexp, POSIX)
            if err != nil {
                t.common.errorf("Parse(%#q, POSIX): %v", regexp, err)
            }
        }
    }
}

export function test_to_string_equivalent_parse(mutable t: &testing::T) {
    for tt in parse_tests {
        let (mutable re, err) = parse(tt.regexp, TEST_FLAGS)
        if err != nil {
            t.common.errorf("Parse(%#q): %v", tt.regexp, err)
            continue
        }
        if tt.dump == "" {
            continue
        }
        let d = dump(re)
        if d != tt.dump {
            t.common.errorf("Parse(%#q).Dump() = %#q want %#q", tt.regexp, d, tt.dump)
            continue
        }
        let s = re.string()
        if s != tt.regexp {
            let (mutable nre, err) = parse(s, TEST_FLAGS)
            if err != nil {
                t.common.errorf("Parse(%#q.String() = %#q): %v", tt.regexp, s, err)
                continue
            }
            let nd = dump(nre)
            if d != nd {
                t.common.errorf("Parse(%#q) -> %#q; %#q vs %#q", tt.regexp, s, d, nd)
            }
            let ns = nre.string()
            if s != ns {
                t.common.errorf("Parse(%#q) -> %#q -> %#q", tt.regexp, s, ns)
            }
        }
    }
}

let string_tests: [struct { re: string, out: string }] = [
    struct { re: string, out: string } { re: "x(?i:ab*c|d?e)1", out: "x(?i:AB*C|D?E)1" },
    struct { re: string, out: string } { re: "x(?i:ab*cd?e)1", out: "x(?i:AB*CD?E)1" },
    struct { re: string, out: string } { re: "0(?i:ab*c|d?e)1", out: "(?i:0(?:AB*C|D?E)1)" },
    struct { re: string, out: string } { re: "0(?i:ab*cd?e)1", out: "(?i:0AB*CD?E1)" },
    struct { re: string, out: string } { re: "x(?i:ab*c|d?e)", out: "x(?i:AB*C|D?E)" },
    struct { re: string, out: string } { re: "x(?i:ab*cd?e)", out: "x(?i:AB*CD?E)" },
    struct { re: string, out: string } { re: "0(?i:ab*c|d?e)", out: "(?i:0(?:AB*C|D?E))" },
    struct { re: string, out: string } { re: "0(?i:ab*cd?e)", out: "(?i:0AB*CD?E)" },
    struct { re: string, out: string } { re: "(?i:ab*c|d?e)1", out: "(?i:(?:AB*C|D?E)1)" },
    struct { re: string, out: string } { re: "(?i:ab*cd?e)1", out: "(?i:AB*CD?E1)" },
    struct { re: string, out: string } { re: "(?i:ab)[123](?i:cd)", out: "(?i:AB[1-3]CD)" },
    struct { re: string, out: string } { re: "(?i:ab*c|d?e)", out: "(?i:AB*C|D?E)" },
    struct { re: string, out: string } { re: "[Aa][Bb]", out: "(?i:AB)" },
    struct { re: string, out: string } { re: "[Aa][Bb]*[Cc]", out: "(?i:AB*C)" },
    struct { re: string, out: string } { re: "A(?:[Bb][Cc]|[Dd])[Zz]", out: "A(?i:(?:BC|D)Z)" },
    struct { re: string, out: string } { re: "[Aa](?:[Bb][Cc]|[Dd])Z", out: "(?i:A(?:BC|D))Z" }
]

export function test_string(mutable t: &testing::T) {
    for tt in string_tests {
        let (mutable re, err) = parse(tt.re, PERL)
        if err != nil {
            t.common.errorf("Parse(%#q): %v", tt.re, err)
            continue
        }
        let out = re.string()
        if out != tt.out {
            t.common.errorf("Parse(%#q).String() = %#q, want %#q", tt.re, out, tt.out)
        }
    }
}
