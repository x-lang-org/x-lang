// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/internal/obj/x86/obj6_test.go
module x86_test

import bufio
import bytes
import fmt
import internal.testenv
import os
import path.filepath
import regexp
import strconv
import strings
import testing

const TESTDATA = "\nMOVQ AX, AX -> MOVQ AX, AX\n\nLEAQ name(SB), AX -> MOVQ name@GOT(SB), AX\nLEAQ name+10(SB), AX -> MOVQ name@GOT(SB), AX; LEAQ 10(AX), AX\nMOVQ $name(SB), AX -> MOVQ name@GOT(SB), AX\nMOVQ $name+10(SB), AX -> MOVQ name@GOT(SB), AX; LEAQ 10(AX), AX\n\nMOVQ name(SB), AX -> NOP; MOVQ name@GOT(SB), R15; MOVQ (R15), AX\nMOVQ name+10(SB), AX -> NOP; MOVQ name@GOT(SB), R15; MOVQ 10(R15), AX\n\nCMPQ name(SB), $0 -> NOP; MOVQ name@GOT(SB), R15; CMPQ (R15), $0\n\nMOVQ $1, name(SB) -> NOP; MOVQ name@GOT(SB), R15; MOVQ $1, (R15)\nMOVQ $1, name+10(SB) -> NOP; MOVQ name@GOT(SB), R15; MOVQ $1, 10(R15)\n"

export struct ParsedTestData {
    input: string,
    marks: [integer],
    marker_to_input: {integer: [string]},
    marker_to_expected: {integer: [string]},
    marker_to_output: {integer: [string]},
}

const MARKER_START = 1234

function parse_test_data(mutable t: &testing::T) -> &ParsedTestData {
    let mutable r = &ParsedTestData {}
    let mutable scanner = bufio::new_scanner(strings::new_reader(TESTDATA))
    r.marker_to_input = ({integer: [string]})::new()
    r.marker_to_expected = ({integer: [string]})::new()
    let mutable marker = MARKER_START
    let mutable input_insns = []
    while scanner.scan() {
        let line = scanner.text()
        if strings::trim_space(line).length() == 0 {
            continue
        }
        let parts = strings::split(line, "->")
        if parts.length() != 2 {
            t.common.fatalf("malformed line %v", line)
        }
        r.marks = r.marks.appending(marker)
        let marker_insn = fmt::sprintf("MOVQ $%d, AX", marker)
        input_insns = input_insns.appending(marker_insn)
        for input_insn in strings::split(parts[0], ";") {
            input_insns = input_insns.appending(input_insn)
            r.marker_to_input[marker] = r.marker_to_input[marker].appending(normalize(input_insn))
        }
        for expected_insn in strings::split(parts[1], ";") {
            r.marker_to_expected[marker] = r.marker_to_expected[marker].appending(normalize(expected_insn))
        }
        marker += 1
    }
    r.input = "TEXT ·foo(SB),$0\n" + strings::join(input_insns, "\n") + "\n"
    return r
}

let mutable spaces_re: &regexp::Regexp = regexp::must_compile("\\s+")

function normalize(s: string) -> string {
    return spaces_re.replace_all_literal_string(strings::trim_space(s), " ")
}

function asm_output(mutable t: &testing::T, s: string) -> [byte] {
    let tmpdir = t.common.temp_dir()
    let (mutable tmpfile, mutable err) = os::create(filepath::join(tmpdir, "input.s"))
    if err != nil {
        t.common.fatal(err)
    }
    defer tmpfile.close()
    (_, err) = tmpfile.write_string(s)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable cmd = testenv::command(t, testenv::go_tool_path(t), "tool", "asm", "-S", "-dynlink", "-o", filepath::join(tmpdir, "output.6"), tmpfile.name())
    cmd.env = os::environ().appending_all(["GOARCH=amd64", "GOOS=linux", "GOPATH=" + filepath::join(tmpdir, "_gopath")])
    let mutable asmout: [byte] = nil
    (asmout, err) = cmd.combined_output()
    if err != nil {
        t.common.fatalf("error %s output %s", err, asmout)
    }
    return asmout
}

function parse_output(mutable t: &testing::T, mutable td: &ParsedTestData, asmout: [byte]) {
    let mutable scanner = bufio::new_scanner(bytes::new_reader(asmout))
    let mutable marker = regexp::must_compile("MOVQ \\$([0-9]+), AX")
    let mutable mark = -1
    td.marker_to_output = ({integer: [string]})::new()
    while scanner.scan() {
        let line = scanner.text()
        if line[0] != '\t' {
            continue
        }
        let parts = strings::split_n(line, "\t", 3)
        if parts.length() != 3 {
            continue
        }
        let n = normalize(parts[2])
        let mark_matches = marker.find_string_submatch(n)
        if mark_matches != nil {
            (mark, _) = strconv::atoi(mark_matches[1])
            {
                let (_, ok) = td.marker_to_input[mark]
                if not ok {
                    t.common.fatalf("unexpected marker %d", mark)
                }
            }
        } else if mark != -1 {
            td.marker_to_output[mark] = td.marker_to_output[mark].appending(n)
        }
    }
}

export function test_dynlink(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    if os::getenv("GOHOSTARCH") != "" {
        t.common.skip("skipping when GOHOSTARCH is set")
    }
    let testdata = parse_test_data(t)
    let asmout = asm_output(t, testdata.input)
    parse_output(t, testdata, asmout)
    for m in testdata.marks {
        let i = strings::join(testdata.marker_to_input[m], "; ")
        let o = strings::join(testdata.marker_to_output[m], "; ")
        let e = strings::join(testdata.marker_to_expected[m], "; ")
        if o != e {
            if o == i {
                t.common.errorf("%s was unchanged; should have become %s", i, e)
            } else {
                t.common.errorf("%s became %s; should have become %s", i, o, e)
            }
        } else if i != e {
            t.common.logf("%s correctly became %s", i, o)
        }
    }
}
