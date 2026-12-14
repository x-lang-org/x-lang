// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build race
// This program is used to verify the race detector
// by running the tests and parsing their output.
// It does not check stack correctness, completeness or anything else:
// it merely verifies that if a test is expected to be racy
// then the race is detected.

// Translated from go1.27.5 src/runtime/race/race_test.go
module race_test

import bufio
import bytes
import errors
import fmt
import internal.testenv
import io
import log
import math.rand
import os
import os.exec
import path.filepath
import strings
import sync
import sync.atomic
import testing
import unsafe as _

//go:linkname passed_tests runtime/race.passedTests
let passed_tests = 0

//go:linkname total_tests runtime/race.totalTests
let total_tests = 0

//go:linkname false_pos runtime/race.falsePos
let false_pos = 0

//go:linkname false_neg runtime/race.falseNeg
let false_neg = 0

//go:linkname failing_pos runtime/race.failingPos
let failing_pos = 0

//go:linkname failing_neg runtime/race.failingNeg
let failing_neg = 0

let failed = false

const VISIBLE_LEN = 40

const TEST_PREFIX = "=== RUN   Test"

//go:linkname test_race runtime/race.TestRace
export function test_race(mutable t: &testing::T) {
    let (test_output, err) = run_tests(t)
    if err != nil {
        t.fatalf("Failed to run tests: %v\n%v", err, test_output as string)
    }
    let reader = bufio::new_reader(bytes::new_reader(test_output))
    let mutable func_name = ""
    let mutable tsan_log: [string] = nil
    loop {
        let (s, err) = next_line(reader)
        if err != nil {
            fmt::printf("%s\n", process_log(func_name, tsan_log))
            break
        }
        if strings::has_prefix(s, TEST_PREFIX) {
            fmt::printf("%s\n", process_log(func_name, tsan_log))
            tsan_log = ([string])::with_capacity(100)
            func_name = s[TEST_PREFIX.length()..]
        } else {
            tsan_log = tsan_log.appending(s)
        }
    }
    if total_tests == 0 {
        t.fatalf("failed to parse test output:\n%s", test_output)
    }
    fmt::printf("\nPassed %d of %d tests (%.02f%%, %d+, %d-)\n", passed_tests, total_tests, 100 * (passed_tests as float) / (total_tests as float), false_pos, false_neg)
    fmt::printf("%d expected failures (%d has not fail)\n", failing_pos + failing_neg, failing_neg)
    if failed {
        t.fail()
    }
}

//go:linkname next_line runtime/race.nextLine
// next_line is a wrapper around bufio.Reader.ReadString.
// It reads a line up to the next '\n' character. Error
// is non-nil if there are no lines left, and nil
// otherwise.
function next_line(mutable r: &bufio::Reader) -> (string, Error) {
    let (s, err) = r.read_string('\n')
    if err != nil {
        if err != io::eof {
            log::fatalf("nextLine: expected EOF, received %v", err)
        }
        return (s, err)
    }
    return (s[..<s.length() - 1], nil)
}

//go:linkname process_log runtime/race.processLog
// process_log verifies whether the given ThreadSanitizer's log
// contains a race report, checks this information against
// the name of the testcase and returns the result of this
// comparison.
function process_log(test_name: string, tsan_log: [string]) -> string {
    if not strings::has_prefix(test_name, "Race") and not strings::has_prefix(test_name, "NoRace") {
        return ""
    }
    let mutable got_race = false
    for s in tsan_log {
        if strings::contains(s, "DATA RACE") {
            got_race = true
            break
        }
        if strings::contains(s, "fatal error: concurrent map") {
            got_race = true
            break
        }
        if strings::contains(s, "--- SKIP:") {
            return fmt::sprintf("%-*s SKIPPED", VISIBLE_LEN, test_name)
        }
    }
    let failing = strings::contains(test_name, "Failing")
    let exp_race = not strings::has_prefix(test_name, "No")
    if exp_race == got_race {
        passed_tests += 1
        total_tests += 1
        if failing {
            failed = true
            failing_neg += 1
        }
        return fmt::sprintf("%-*s .", VISIBLE_LEN, test_name)
    }
    let mutable pos = ""
    if exp_race {
        false_neg += 1
    } else {
        false_pos += 1
        pos = "+"
    }
    if failing {
        failing_pos += 1
    } else {
        failed = true
    }
    total_tests += 1
    return fmt::sprintf("%-*s %s%s", VISIBLE_LEN, test_name, "FAILED", pos)
}

//go:linkname run_tests runtime/race.runTests
// run_tests assures that the package and its dependencies is
// built with instrumentation enabled and returns the output of 'go test'
// which includes possible data race reports from ThreadSanitizer.
function run_tests(t: &testing::T) -> ([byte], Error) {
    let (tests, err) = filepath::glob("./testdata/*_test.go")
    if err != nil {
        return (nil, err)
    }
    let mutable args = ["test", "-race", "-v"]
    args = args.extend(tests)
    let mutable cmd = exec::command(testenv::go_tool_path(t), args...)
    for env in os::environ() {
        if strings::has_prefix(env, "GOMAXPROCS=") or strings::has_prefix(env, "GODEBUG=") or strings::has_prefix(env, "GORACE=") {
            continue
        }
        cmd.env = cmd.env.appending(env)
    }
    cmd.env = cmd.env.appending_all(["GOMAXPROCS=1", "GORACE=suppress_equal_stacks=0 suppress_equal_addresses=0"])
    let (out, _) = cmd.combined_output()
    let fatals = bytes::count(out, "fatal error:" as [byte])
    let map_fatals = bytes::count(out, "fatal error: concurrent map" as [byte])
    if fatals > map_fatals {
        return (out, errors::new("runtime fatal error"))
    }
    if map_fatals != 0 {
        return (out, nil)
    }
    if not bytes::contains(out, "ALL TESTS COMPLETE" as [byte]) {
        return (out, errors::new("not all tests ran"))
    }
    return (out, nil)
}

//go:linkname test_issue8102 runtime/race.TestIssue8102
export function test_issue8102(t: &testing::T) {
    // If this compiles with -race, the test passes.
    struct S {
        x: any,
        i: integer,
    }
    let c = Channel<integer>::new()
    let a = ([&integer; 2])::zero()
    loop {
        if t != nil {
            break
        }
        c.send(*a[S {}.i])
    }
}

//go:linkname test_issue9137 runtime/race.TestIssue9137
export function test_issue9137(mutable t: &testing::T) {
    let mutable a = ["a"]
    let i = 0
    (a[i], a[a.length() - 1], a) = (a[a.length() - 1], "", a[..<a.length() - 1])
    if a.length() != 0 or a[..<1][0] != "" {
        t.errorf("mangled a: %q %q", a, a[..<1])
    }
}

//go:linkname benchmark_sync_leak runtime/race.BenchmarkSyncLeak
export function benchmark_sync_leak(b: &testing::B) {
    const G = 1000
    const S = 1000
    const H = 10
    let mutable wg = sync::WaitGroup {}
    wg.add(G)
    {
        let mutable g = 0
        while g < G {
            concurrently { function() {
                defer wg.done()
                let mutable hold = ([[uint32]])::with_length(H)
                {
                    let mutable i = 0
                    while i < b.n {
                        let mutable a = ([uint32])::with_length(S)
                        atomic::add_uint32(&a[rand::intn(a.length())], 1)
                        hold[rand::intn(hold.length())] = a
                        i += 1
                    }
                }
                _ = hold
            }() }
            g += 1
        }
    }
    wg.wait()
}

//go:linkname benchmark_stack_leak runtime/race.BenchmarkStackLeak
export function benchmark_stack_leak(b: &testing::B) {
    let done = Channel<boolean>::new(1)
    {
        let mutable i = 0
        while i < b.n {
            concurrently { function() {
                grow_stack(rand::intn(100))
                done.send(true)
            }() }
            done.receive()
            i += 1
        }
    }
}

//go:linkname grow_stack runtime/race.growStack
function grow_stack(i: integer) {
    if i == 0 {
        return
    }
    grow_stack(i - 1)
}
