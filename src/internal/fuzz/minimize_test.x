// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build darwin || freebsd || linux || openbsd || windows

// Translated from go1.27.5 src/internal/fuzz/minimize_test.go
module fuzz

import bytes
import context
import errors
import fmt
import reflect
import testing
import time
import unicode
import unicode.utf8

export function test_minimize_input(mutable t: &testing::T) {
    struct Testcase {
        name: string,
        fn: (CorpusEntry) -> Error,
        input: [any],
        expected: [any],
    }
    let cases: [Testcase] = [Testcase {
        name: "ones_byte",
        fn: function(e: CorpusEntry) -> Error {
            let b = assert_as<[byte]>(e.values[0])
            let mutable ones = 0
            for v in b {
                if v == 1 {
                    ones += 1
                }
            }
            if ones == 3 {
                return fmt::errorf("bad %v", e.values[0])
            }
            return nil
        },
        input: [([byte]) { 0, 0, 1, 0, 1, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 }],
        expected: [([byte]) { 1, 1, 1 }],
    }, Testcase {
        name: "single_bytes",
        fn: function(e: CorpusEntry) -> Error {
            let b = assert_as<[byte]>(e.values[0])
            if b.length() < 2 {
                return nil
            }
            if b.length() == 2 and b[0] == 1 and b[1] == 2 {
                return nil
            }
            return fmt::errorf("bad %v", e.values[0])
        },
        input: [([byte]) { 1, 2, 3, 4, 5 }],
        expected: ["00" as [byte]],
    }, Testcase {
        name: "set_of_bytes",
        fn: function(e: CorpusEntry) -> Error {
            let b = assert_as<[byte]>(e.values[0])
            if b.length() < 3 {
                return nil
            }
            if bytes::equal(b, [0, 1, 2, 3, 4, 5]) or bytes::equal(b, [0, 4, 5]) {
                return fmt::errorf("bad %v", e.values[0])
            }
            return nil
        },
        input: [([byte]) { 0, 1, 2, 3, 4, 5 }],
        expected: [([byte]) { 0, 4, 5 }],
    }, Testcase {
        name: "non_ascii_bytes",
        fn: function(e: CorpusEntry) -> Error {
            let b = assert_as<[byte]>(e.values[0])
            if b.length() == 3 {
                return fmt::errorf("bad %v", e.values[0])
            }
            return nil
        },
        input: ["ท" as [byte]],
        expected: ["000" as [byte]],
    }, Testcase {
        name: "ones_string",
        fn: function(e: CorpusEntry) -> Error {
            let b = assert_as<string>(e.values[0])
            let mutable ones = 0
            for v in b {
                if v == '1' {
                    ones += 1
                }
            }
            if ones == 3 {
                return fmt::errorf("bad %v", e.values[0])
            }
            return nil
        },
        input: ["001010001000000000000000000"],
        expected: ["111"],
    }, Testcase {
        name: "string_length",
        fn: function(e: CorpusEntry) -> Error {
            let b = assert_as<string>(e.values[0])
            if b.length() == 5 {
                return fmt::errorf("bad %v", e.values[0])
            }
            return nil
        },
        input: ["zzzzz"],
        expected: ["00000"],
    }, Testcase {
        name: "string_with_letter",
        fn: function(e: CorpusEntry) -> Error {
            let b = assert_as<string>(e.values[0])
            let (r, _) = utf8::decode_rune(b as [byte])
            if unicode::is_letter(r) {
                return fmt::errorf("bad %v", e.values[0])
            }
            return nil
        },
        input: ["ZZZZZ"],
        expected: ["A"],
    }]
    for tc in cases {
        t.run(tc.name, function(mutable t: &testing::T) {
            t.parallel()
            let mutable ws = &WorkerServer { fuzz_fn: function(e: CorpusEntry) -> (time::Duration, Error) {
                return (time::SECOND, tc.fn(e))
            } }
            let mem = &SharedMem { region: ([byte])::with_length(100) }
            let vals = tc.input
            let (success, err) = ws.minimize_input(context::background(), vals, mem, MinimizeArgs {})
            if not success {
                t.errorf("minimizeInput did not succeed")
            }
            if err == nil {
                t.fatal("minimizeInput didn't provide an error")
            }
            {
                let expected = fmt::sprintf("bad %v", tc.expected[0])
                if err.error() != expected {
                    t.errorf("unexpected error: got %q, want %q", err, expected)
                }
            }
            if not reflect::deep_equal(vals, tc.expected) {
                t.errorf("unexpected results: got %v, want %v", vals, tc.expected)
            }
        })
    }
}

// test_minimize_flaky checks that if we're minimizing an interesting
// input and a flaky failure occurs, that minimization was not indicated
// to be successful, and the error isn't returned (since it's flaky).
export function test_minimize_flaky(mutable t: &testing::T) {
    let mutable ws = &WorkerServer { fuzz_fn: function(e: CorpusEntry) -> (time::Duration, Error) {
        return (time::SECOND, errors::new("ohno"))
    } }
    let mutable mem = &SharedMem { region: ([byte])::with_length(100) }
    let vals: [any] = [nil as [byte]]
    let args = MinimizeArgs { keep_coverage: ([byte])::with_length(coverage_snapshot.length()) }
    let (success, err) = ws.minimize_input(context::background(), vals, mem, args)
    if success {
        t.error("unexpected success")
    }
    if err != nil {
        t.errorf("unexpected error: %v", err)
    }
    {
        let count = mem.header().count
        if count != 1 {
            t.errorf("count: got %d, want 1", count)
        }
    }
}
