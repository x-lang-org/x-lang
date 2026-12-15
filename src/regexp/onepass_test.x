// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/regexp/onepass_test.x
module regexp

import regexp.syntax
import slices
import strings
import testing

let rune_merge_tests: [struct { left: [character], right: [character], merged: [character], next: [uint32], left_pc: uint32, right_pc: uint32 }] = [struct { left: [int32], right: [int32], merged: [int32], next: [uint32], left_pc: uint32, right_pc: uint32 } {
    left: [69, 69],
    right: ([character])::with_length(0),
    merged: [69, 69],
    next: [1],
    left_pc: 1,
    right_pc: 2,
}, struct { left: [int32], right: [int32], merged: [int32], next: [uint32], left_pc: uint32, right_pc: uint32 } {
    left: [69, 69],
    right: [69, 69],
    merged: ([character])::with_length(0),
    next: [MERGE_FAILED],
    left_pc: 1,
    right_pc: 1,
}, struct { left: [int32], right: [int32], merged: [int32], next: [uint32], left_pc: uint32, right_pc: uint32 } {
    left: [69, 69],
    right: [69, 69],
    merged: ([character])::with_length(0),
    next: [MERGE_FAILED],
    left_pc: 1,
    right_pc: 2,
}, struct { left: [int32], right: [int32], merged: [int32], next: [uint32], left_pc: uint32, right_pc: uint32 } {
    left: [69, 69],
    right: [71, 71],
    merged: [69, 69, 71, 71],
    next: [1, 2],
    left_pc: 1,
    right_pc: 2,
}, struct { left: [int32], right: [int32], merged: [int32], next: [uint32], left_pc: uint32, right_pc: uint32 } {
    left: [71, 71],
    right: [69, 69],
    merged: [69, 69, 71, 71],
    next: [2, 1],
    left_pc: 1,
    right_pc: 2,
}, struct { left: [int32], right: [int32], merged: [int32], next: [uint32], left_pc: uint32, right_pc: uint32 } {
    left: [60, 60, 71, 71, 101, 101],
    right: [69, 69, 88, 88],
    merged: [60, 60, 69, 69, 71, 71, 88, 88, 101, 101],
    next: [1, 2, 1, 2, 1],
    left_pc: 1,
    right_pc: 2,
}, struct { left: [int32], right: [int32], merged: [int32], next: [uint32], left_pc: uint32, right_pc: uint32 } {
    left: [69, 74],
    right: [71, 71],
    merged: ([character])::with_length(0),
    next: [MERGE_FAILED],
    left_pc: 1,
    right_pc: 2,
}, struct { left: [int32], right: [int32], merged: [int32], next: [uint32], left_pc: uint32, right_pc: uint32 } {
    left: [69, 74],
    right: [68, 75],
    merged: ([character])::with_length(0),
    next: [MERGE_FAILED],
    left_pc: 1,
    right_pc: 2,
}, struct { left: [int32], right: [int32], merged: [int32], next: [uint32], left_pc: uint32, right_pc: uint32 } {
    left: [69, 74],
    right: [74, 75],
    merged: ([character])::with_length(0),
    next: [MERGE_FAILED],
    left_pc: 1,
    right_pc: 2,
}, struct { left: [int32], right: [int32], merged: [int32], next: [uint32], left_pc: uint32, right_pc: uint32 } {
    left: [69, 74],
    right: [65, 69],
    merged: ([character])::with_length(0),
    next: [MERGE_FAILED],
    left_pc: 1,
    right_pc: 2,
}, struct { left: [int32], right: [int32], merged: [int32], next: [uint32], left_pc: uint32, right_pc: uint32 } {
    left: [69, 74],
    right: [71, 74],
    merged: ([character])::with_length(0),
    next: [MERGE_FAILED],
    left_pc: 1,
    right_pc: 2,
}, struct { left: [int32], right: [int32], merged: [int32], next: [uint32], left_pc: uint32, right_pc: uint32 } {
    left: [69, 74],
    right: [65, 71],
    merged: ([character])::with_length(0),
    next: [MERGE_FAILED],
    left_pc: 1,
    right_pc: 2,
}, struct { left: [int32], right: [int32], merged: [int32], next: [uint32], left_pc: uint32, right_pc: uint32 } {
    left: [69, 74, 60, 65],
    right: [66, 67],
    merged: ([character])::with_length(0),
    next: [MERGE_FAILED],
    left_pc: 1,
    right_pc: 2,
}]

export function test_merge_rune_set(mutable t: &testing::T) {
    for (ix, test) in rune_merge_tests {
        let (merged, next) = merge_rune_sets(&test.left, &test.right, test.left_pc, test.right_pc)
        if not slices::equal(merged, test.merged) {
            t.errorf("mergeRuneSet :%d (%v, %v) merged\n have\n%v\nwant\n%v", ix, test.left, test.right, merged, test.merged)
        }
        if not slices::equal(next, test.next) {
            t.errorf("mergeRuneSet :%d(%v, %v) next\n have\n%v\nwant\n%v", ix, test.left, test.right, next, test.next)
        }
    }
}

let one_pass_tests: [struct { re: string, is_one_pass: boolean }] = [
    struct { re: string, is_one_pass: boolean } { re: "^(?:a|(?:a*))$", is_one_pass: false },
    struct { re: string, is_one_pass: boolean } { re: "^(?:(a)|(?:a*))$", is_one_pass: false },
    struct { re: string, is_one_pass: boolean } { re: "^(?:(?:(?:.(?:$))?))$", is_one_pass: true },
    struct { re: string, is_one_pass: boolean } { re: "^abcd$", is_one_pass: true },
    struct { re: string, is_one_pass: boolean } { re: "^abcd", is_one_pass: true },
    struct { re: string, is_one_pass: boolean } { re: "^(?:(?:a{0,})*?)$", is_one_pass: false },
    struct { re: string, is_one_pass: boolean } { re: "^(?:(?:a+)*)$", is_one_pass: true },
    struct { re: string, is_one_pass: boolean } { re: "^(?:(?:a|(?:aa)))$", is_one_pass: true },
    struct { re: string, is_one_pass: boolean } { re: "^(?:[^\\s\\S])$", is_one_pass: true },
    struct { re: string, is_one_pass: boolean } { re: "^(?:(?:a{3,4}){0,})$", is_one_pass: false },
    struct { re: string, is_one_pass: boolean } { re: "^(?:(?:(?:a*)+))$", is_one_pass: true },
    struct { re: string, is_one_pass: boolean } { re: "^[a-c]+$", is_one_pass: true },
    struct { re: string, is_one_pass: boolean } { re: "^[a-c]*$", is_one_pass: true },
    struct { re: string, is_one_pass: boolean } { re: "^(?:a*)$", is_one_pass: true },
    struct { re: string, is_one_pass: boolean } { re: "^(?:(?:aa)|a)$", is_one_pass: true },
    struct { re: string, is_one_pass: boolean } { re: "^[a-c]*", is_one_pass: false },
    struct { re: string, is_one_pass: boolean } { re: "^...$", is_one_pass: true },
    struct { re: string, is_one_pass: boolean } { re: "^...", is_one_pass: true },
    struct { re: string, is_one_pass: boolean } { re: "^(?:a|(?:aa))$", is_one_pass: true },
    struct { re: string, is_one_pass: boolean } { re: "^a((b))c$", is_one_pass: true },
    struct { re: string, is_one_pass: boolean } { re: "^a.[l-nA-Cg-j]?e$", is_one_pass: true },
    struct { re: string, is_one_pass: boolean } { re: "^a((b))$", is_one_pass: true },
    struct { re: string, is_one_pass: boolean } { re: "^a(?:(b)|(c))c$", is_one_pass: true },
    struct { re: string, is_one_pass: boolean } { re: "^a(?:(b*)|(c))c$", is_one_pass: false },
    struct { re: string, is_one_pass: boolean } { re: "^a(?:b|c)$", is_one_pass: true },
    struct { re: string, is_one_pass: boolean } { re: "^a(?:b?|c)$", is_one_pass: true },
    struct { re: string, is_one_pass: boolean } { re: "^a(?:b?|c?)$", is_one_pass: false },
    struct { re: string, is_one_pass: boolean } { re: "^a(?:b?|c+)$", is_one_pass: true },
    struct { re: string, is_one_pass: boolean } { re: "^a(?:b+|(bc))d$", is_one_pass: false },
    struct { re: string, is_one_pass: boolean } { re: "^a(?:bc)+$", is_one_pass: true },
    struct { re: string, is_one_pass: boolean } { re: "^a(?:[bcd])+$", is_one_pass: true },
    struct { re: string, is_one_pass: boolean } { re: "^a((?:[bcd])+)$", is_one_pass: true },
    struct { re: string, is_one_pass: boolean } { re: "^a(:?b|c)*d$", is_one_pass: true },
    struct { re: string, is_one_pass: boolean } { re: "^.bc(d|e)*$", is_one_pass: true },
    struct { re: string, is_one_pass: boolean } { re: "^(?:(?:aa)|.)$", is_one_pass: false },
    struct { re: string, is_one_pass: boolean } { re: "^(?:(?:a{1,2}){1,2})$", is_one_pass: false },
    struct { re: string, is_one_pass: boolean } { re: "^l" + strings::repeat("o", 2 << 8) + "ng$", is_one_pass: true }
]

export function test_compile_one_pass(mutable t: &testing::T) {
    let mutable p: &syntax::Prog = nil
    let mutable re: &syntax::Regexp = nil
    let mutable err: Error = nil
    for test in one_pass_tests {
        {
            (re, err) = syntax::parse(test.re, syntax::PERL)
            if err != nil {
                t.errorf("Parse(%q) got err:%s, want success", test.re, err)
                continue
            }
        }
        re = re.simplify()
        {
            (p, err) = syntax::compile(re)
            if err != nil {
                t.errorf("Compile(%q) got err:%s, want success", test.re, err)
                continue
            }
        }
        let is_one_pass = compile_one_pass(p) != nil
        if is_one_pass != test.is_one_pass {
            t.errorf("CompileOnePass(%q) got isOnePass=%v, expected %v", test.re, is_one_pass, test.is_one_pass)
        }
    }
}

// TODO(cespare): Unify with onePassTests and rationalize one-pass test cases.
let one_pass_tests1: [struct { re: string, match: string }] = [struct { re: string, match: string } { re: "^a(/b+(#c+)*)*$", match: "a/b#c" }]

export function test_run_one_pass(mutable t: &testing::T) {
    for test in one_pass_tests1 {
        let (mutable re, err) = compile(test.re)
        if err != nil {
            t.errorf("Compile(%q): got err: %s", test.re, err)
            continue
        }
        if re.onepass == nil {
            t.errorf("Compile(%q): got nil, want one-pass", test.re)
            continue
        }
        if not re.match_string(test.match) {
            t.errorf("onepass %q did not match %q", test.re, test.match)
        }
    }
}
