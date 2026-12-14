// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/generate/generate_test.go
module generate

import internal.testenv
import os
import path.filepath
import reflect
import runtime
import testing

struct SplitTest {
    in: string,
    out: [string],
}

// Same as above, except including source line number to set
struct SplitTestWithLine {
    in: string,
    out: [string],
    line_number: integer,
}

const ANY_LINE_NO = 0

let split_tests: [SplitTest] = [
    SplitTest { in: "", out: nil }, SplitTest { in: "x", out: ["x"] },
    SplitTest { in: " a b\tc ", out: ["a", "b", "c"] },
    SplitTest { in: " \" a \" ", out: [" a "] },
    SplitTest { in: "$GOARCH", out: [runtime::GOARCH] },
    SplitTest { in: "$GOOS", out: [runtime::GOOS] },
    SplitTest { in: "$GOFILE", out: ["proc.go"] },
    SplitTest { in: "$GOPACKAGE", out: ["sys"] },
    SplitTest { in: "a $XXNOTDEFINEDXX b", out: ["a", "", "b"] },
    SplitTest { in: "/$XXNOTDEFINED/", out: ["//"] },
    SplitTest { in: "/$DOLLAR/", out: ["/$/"] },
    SplitTest { in: "yacc -o $GOARCH/yacc_$GOFILE", out: ["go", "tool", "yacc", "-o", runtime::GOARCH + "/yacc_proc.go"] }
]

export function test_generate_command_parse(mutable t: &testing::T) {
    let dir = filepath::join(testenv::goroot(t), "src", "sys")
    let mutable g = &Generator {
        r: nil,
        path: filepath::join(dir, "proc.go"),
        dir: dir,
        file: "proc.go",
        pkg: "sys",
        commands: ({string: [string]})::new(),
    }
    g.set_env()
    g.set_shorthand(["-command", "yacc", "go", "tool", "yacc"])
    for test in split_tests {
        let mutable got = g.split("//go:generate " + test.in + "\n")
        if not reflect::deep_equal(got, test.out) {
            t.common.errorf("split(%q): got %q expected %q", test.in, got, test.out)
        }
        got = g.split("//go:generate " + test.in + "\r\n")
        if not reflect::deep_equal(got, test.out) {
            t.common.errorf("split(%q): got %q expected %q", test.in, got, test.out)
        }
    }
}

// These environment variables will be undefined before the splitTestWithLine tests
let undef_env_list = ["_XYZZY_"]

// These environment variables will be defined before the splitTestWithLine tests
let def_env_map = { "_PLUGH_": "SomeVal", "_X": "Y" }

// test_generate_command_shorthand - similar to TestGenerateCommandParse,
// except:
// 1. if the result starts with -command, record that shorthand
// before moving on to the next test.
// 2. If a source line number is specified, set that in the parser
// before executing the test.  i.e., execute the split as if it
// processing that source line.
export function test_generate_command_shorthand(mutable t: &testing::T) {
    let dir = filepath::join(testenv::goroot(t), "src", "sys")
    let mutable g = &Generator {
        r: nil,
        path: filepath::join(dir, "proc.go"),
        dir: dir,
        file: "proc.go",
        pkg: "sys",
        commands: ({string: [string]})::new(),
    }
    let mutable in_line: string = ""
    let mutable expected: [string] = nil
    let mutable got: [string] = nil
    g.set_env()
    for i in 0..<undef_env_list.length() {
        os::unsetenv(undef_env_list[i])
    }
    for k in def_env_map.keys() {
        os::setenv(k, def_env_map[k])
    }
    in_line = "//go:generate -command CMD0 \"ab${_X}cd\""
    expected = ["-command", "CMD0", "abYcd"]
    got = g.split(in_line + "\n")
    if not reflect::deep_equal(got, expected) {
        t.common.errorf("split(%q): got %q expected %q", in_line, got, expected)
    }
    in_line = "//go:generate -command CMD0 \"ab${DOLLAR}{_X}cd\""
    expected = ["-command", "CMD0", "ab${_X}cd"]
    got = g.split(in_line + "\n")
    if not reflect::deep_equal(got, expected) {
        t.common.errorf("split(%q): got %q expected %q", in_line, got, expected)
    }
    g.set_shorthand(got)
    in_line = "//go:generate CMD0"
    expected = ["abYcd"]
    got = g.split(in_line + "\n")
    if not reflect::deep_equal(got, expected) {
        t.common.errorf("split(%q): got %q expected %q", in_line, got, expected)
    }
    os::setenv("_X", "Z")
    in_line = "//go:generate CMD0"
    expected = ["abZcd"]
    got = g.split(in_line + "\n")
    if not reflect::deep_equal(got, expected) {
        t.common.errorf("split(%q): got %q expected %q", in_line, got, expected)
    }
    os::unsetenv("_X")
    in_line = "//go:generate CMD0"
    expected = ["abcd"]
    got = g.split(in_line + "\n")
    if not reflect::deep_equal(got, expected) {
        t.common.errorf("split(%q): got %q expected %q", in_line, got, expected)
    }
    os::unsetenv("_Z")
    in_line = "//go:generate -command CMD1 \"ab${_Z}cd\""
    expected = ["-command", "CMD1", "abcd"]
    got = g.split(in_line + "\n")
    if not reflect::deep_equal(got, expected) {
        t.common.errorf("split(%q): got %q expected %q", in_line, got, expected)
    }
    g.set_shorthand(got)
    in_line = "//go:generate CMD1"
    expected = ["abcd"]
    got = g.split(in_line + "\n")
    if not reflect::deep_equal(got, expected) {
        t.common.errorf("split(%q): got %q expected %q", in_line, got, expected)
    }
    const VAL = "someNewValue"
    os::setenv("_Z", VAL)
    in_line = "//go:generate -command CMD2 \"ab${DOLLAR}{_Z}cd\""
    expected = ["-command", "CMD2", "ab${_Z}cd"]
    got = g.split(in_line + "\n")
    if not reflect::deep_equal(got, expected) {
        t.common.errorf("split(%q): got %q expected %q", in_line, got, expected)
    }
    g.set_shorthand(got)
    in_line = "//go:generate CMD2"
    expected = ["ab" + VAL + "cd"]
    got = g.split(in_line + "\n")
    if not reflect::deep_equal(got, expected) {
        t.common.errorf("split(%q): got %q expected %q", in_line, got, expected)
    }
}

// Command-related tests for TestGenerateCommandShortHand2
// -- Note line numbers included to check substitutions from "built-in" variable - $GOLINE
let split_tests_lines: [SplitTestWithLine] = [
    SplitTestWithLine { in: "-command TEST1 $GOLINE", out: ["-command", "TEST1", "22"], line_number: 22 },
    SplitTestWithLine { in: "-command TEST2 ${DOLLAR}GOLINE", out: ["-command", "TEST2", "$GOLINE"], line_number: 26 },
    SplitTestWithLine { in: "TEST1", out: ["22"], line_number: 33 },
    SplitTestWithLine { in: "TEST2", out: ["66"], line_number: 66 },
    SplitTestWithLine { in: "TEST1 ''", out: ["22", "''"], line_number: 99 },
    SplitTestWithLine { in: "TEST2 ''", out: ["44", "''"], line_number: 44 }
]

// test_generate_command_short_hand2 - similar to TestGenerateCommandParse,
// except:
// 1. if the result starts with -command, record that shorthand
// before moving on to the next test.
// 2. If a source line number is specified, set that in the parser
// before executing the test.  i.e., execute the split as if it
// processing that source line.
export function test_generate_command_short_hand2(mutable t: &testing::T) {
    let dir = filepath::join(testenv::goroot(t), "src", "sys")
    let mutable g = &Generator {
        r: nil,
        path: filepath::join(dir, "proc.go"),
        dir: dir,
        file: "proc.go",
        pkg: "sys",
        commands: ({string: [string]})::new(),
    }
    g.set_env()
    for test in split_tests_lines {
        if test.line_number != ANY_LINE_NO {
            g.line_num = test.line_number
            g.set_env()
        }
        let mutable got = g.split("//go:generate " + test.in + "\n")
        if not reflect::deep_equal(got, test.out) {
            t.common.errorf("split(%q): got %q expected %q", test.in, got, test.out)
        }
        got = g.split("//go:generate " + test.in + "\r\n")
        if not reflect::deep_equal(got, test.out) {
            t.common.errorf("split(%q): got %q expected %q", test.in, got, test.out)
        }
        if got[0] == "-command" {
            g.set_shorthand(got)
        }
    }
}
