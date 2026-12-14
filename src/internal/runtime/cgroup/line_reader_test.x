// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/runtime/cgroup/line_reader_test.go
module cgroup_test

import internal.runtime.cgroup
import strings
import testing
import unsafe as _

struct NextLine {
    line: string,
    incomplete: boolean,
}

function complete(s: string) -> NextLine {
    return NextLine { line: s }
}

function incomplete(s: string) -> NextLine {
    return NextLine { line: s, incomplete: true }
}

const SCRATCH_SIZE = 8

//go:linkname reader_tests internal/runtime/cgroup.readerTests
let reader_tests: [struct { name: string, contents: string, want: [NextLine] }] = [
    struct { name: string, contents: string, want: [NextLine] } { name: "empty", contents: "" },
    struct { name: string, contents: string, want: [NextLine] } { name: "single", contents: "1234\n", want: [complete("1234")] },
    struct { name: string, contents: string, want: [NextLine] } { name: "single-incomplete", contents: "1234", want: [incomplete("1234")] },
    struct { name: string, contents: string, want: [NextLine] } { name: "single-exact", contents: "1234567\n", want: [complete("1234567")] },
    struct { name: string, contents: string, want: [NextLine] } { name: "single-exact-incomplete", contents: "12345678", want: [incomplete("12345678")] },
    struct { name: string, contents: string, want: [NextLine] } { name: "multi", contents: "1234\n5678\n", want: [complete("1234"), complete("5678")] },
    struct { name: string, contents: string, want: [NextLine] } { name: "multi-short", contents: "12\n34\n56\n78\n", want: [complete("12"), complete("34"), complete("56"), complete("78")] },
    struct { name: string, contents: string, want: [NextLine] } { name: "multi-notrailingnewline", contents: "1234\n5678", want: [complete("1234"), incomplete("5678")] },
    struct { name: string, contents: string, want: [NextLine] } { name: "middle-too-long", contents: "1234\n1234567890\n5678\n", want: [complete("1234"), incomplete("12345678"), complete("5678")] },
    struct { name: string, contents: string, want: [NextLine] } { name: "middle-way-too-long", contents: "1234\n12345678900000000000000000000000000000000000000000000000000\n5678\n", want: [complete("1234"), incomplete("12345678"), complete("5678")] }
]

//go:linkname test_line_reader internal/runtime/cgroup.TestLineReader
export function test_line_reader(mutable t: &testing::T) {
    for tc in reader_tests {
        t.run(tc.name, function(mutable t: &testing::T) {
            let scratch: [byte; SCRATCH_SIZE] = ([byte; 8])::zero()
            let l = cgroup::new_line_reader(0, scratch[..], read_string(tc.contents))
            let mutable got: [NextLine] = nil
            loop {
                let err = l.next()
                if err == cgroup::err_eof {
                    break
                } else if err == cgroup::err_incomplete_line {
                    got = got.appending(incomplete(l.line() as string))
                } else if err != nil {
                    t.fatalf("next got err %v", err)
                } else {
                    got = got.appending(complete(l.line() as string))
                }
            }
            if got.length() != tc.want.length() {
                t.logf("got lines %+v", got)
                t.logf("want lines %+v", tc.want)
                t.fatalf("lineReader got %d lines, want %d", got.length(), tc.want.length())
            }
            for i in 0..<got.length() {
                if got[i].line != tc.want[i].line {
                    t.errorf("line %d got %q want %q", i, got[i].line, tc.want[i].line)
                }
                if got[i].incomplete != tc.want[i].incomplete {
                    t.errorf("line %d got incomplete %v want %v", i, got[i].incomplete, tc.want[i].incomplete)
                }
            }
        })
    }
}

//go:linkname fuzz_line_reader internal/runtime/cgroup.FuzzLineReader
export function fuzz_line_reader(mutable f: &testing::F) {
    for tc in reader_tests {
        f.add(tc.contents)
    }
    f.fuzz(function(mutable t: &testing::T, input: string) {
        let scratch = ([byte])::with_length(SCRATCH_SIZE)
        let reader = cgroup::new_line_reader(0, scratch, read_string(input))
        for expected in strings::lines(input) {
            let err = reader.next()
            let line = reader.line()
            let mutable expected_err: Error = nil
            if expected.length() > SCRATCH_SIZE {
                expected = expected[..<SCRATCH_SIZE]
                expected_err = cgroup::err_incomplete_line
            } else if expected[expected.length() - 1] == '\n' {
                expected = expected[..<expected.length() - 1]
            } else {
                expected_err = cgroup::err_incomplete_line
            }
            if err != expected_err {
                t.fatalf("got err %v, want %v", err, expected_err)
            }
            if line as string != expected {
                t.fatalf("got %q, want %q", line as string, expected)
            }
        }
        let err = reader.next()
        if err != cgroup::err_eof {
            t.fatalf("got %v, want EOF", err)
        }
    })
}
