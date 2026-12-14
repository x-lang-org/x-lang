// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/log/log_test.go
module log

import bufio
import bytes
import errors
import fmt
import internal.testenv
import io
import os
import os.exec
import regexp
import runtime
import strings
import sync
import testing
import time

export const RDATE = "[0-9][0-9][0-9][0-9]/[0-9][0-9]/[0-9][0-9]"

export const RTIME = "[0-9][0-9]:[0-9][0-9]:[0-9][0-9]"

export const RMICROSECONDS = "\\.[0-9][0-9][0-9][0-9][0-9][0-9]"

export const RLINE = "(67|69):"

export const RLONGFILE = ".*/[A-Za-z0-9_\\-]+\\.go:" + RLINE

export const RSHORTFILE = "[A-Za-z0-9_\\-]+\\.go:" + RLINE

struct Tester {
    flag: integer,
    prefix: string,
    pattern: string,
}

let tests: [Tester] = [
    Tester { flag: 0, prefix: "", pattern: "" },
    Tester { flag: 0, prefix: "XXX", pattern: "XXX" },
    Tester { flag: LDATE, prefix: "", pattern: RDATE + " " },
    Tester { flag: LTIME, prefix: "", pattern: RTIME + " " },
    Tester { flag: LTIME | LMSGPREFIX, prefix: "XXX", pattern: RTIME + " XXX" },
    Tester { flag: LTIME | LMICROSECONDS, prefix: "", pattern: RTIME + RMICROSECONDS + " " },
    Tester { flag: LMICROSECONDS, prefix: "", pattern: RTIME + RMICROSECONDS + " " },
    Tester { flag: LLONGFILE, prefix: "", pattern: RLONGFILE + " " },
    Tester { flag: LSHORTFILE, prefix: "", pattern: RSHORTFILE + " " },
    Tester { flag: LLONGFILE | LSHORTFILE, prefix: "", pattern: RSHORTFILE + " " },
    Tester { flag: LDATE | LTIME | LMICROSECONDS | LLONGFILE, prefix: "XXX", pattern: "XXX" + RDATE + " " + RTIME + RMICROSECONDS + " " + RLONGFILE + " " },
    Tester { flag: LDATE | LTIME | LMICROSECONDS | LSHORTFILE, prefix: "XXX", pattern: "XXX" + RDATE + " " + RTIME + RMICROSECONDS + " " + RSHORTFILE + " " },
    Tester { flag: LDATE | LTIME | LMICROSECONDS | LLONGFILE | LMSGPREFIX, prefix: "XXX", pattern: RDATE + " " + RTIME + RMICROSECONDS + " " + RLONGFILE + " XXX" },
    Tester { flag: LDATE | LTIME | LMICROSECONDS | LSHORTFILE | LMSGPREFIX, prefix: "XXX", pattern: RDATE + " " + RTIME + RMICROSECONDS + " " + RSHORTFILE + " XXX" }
]

// Test using Println("hello", 23, "world") or using Printf("hello %d world", 23)
function test_print(mutable t: &testing::T, flag: integer, prefix: string, mutable pattern: string, use_format: boolean) {
    let mutable buf = &strings::Builder {}
    set_output(buf)
    set_flags(flag)
    set_prefix(prefix)
    if use_format {
        printf("hello %d world", 23)
    } else {
        println("hello", 23, "world")
    }
    let mutable line = buf.string()
    line = line[0..<line.length() - 1]
    pattern = "^" + pattern + "hello 23 world$"
    let (matched, err) = regexp::match_string(pattern, line)
    if err != nil {
        t.common.fatal("pattern did not compile:", err)
    }
    if not matched {
        t.common.errorf("log output should match %q is %q", pattern, line)
    }
    set_output(os::stderr)
}

export function test_default(mutable t: &testing::T) {
    {
        let got = default()
        if got != std {
            t.common.errorf("Default [%p] should be std [%p]", got, std)
        }
    }
}

export function test_all(t: &testing::T) {
    for testcase in tests {
        test_print(t, testcase.flag, testcase.prefix, testcase.pattern, false)
        test_print(t, testcase.flag, testcase.prefix, testcase.pattern, true)
    }
}

export function test_output(mutable t: &testing::T) {
    const TEST_STRING = "test"
    let mutable b = strings::Builder {}
    let mutable l = new(&b, "", 0)
    l.println(TEST_STRING)
    {
        let expect = TEST_STRING + "\n"
        if b.string() != expect {
            t.common.errorf("log output should match %q is %q", expect, b.string())
        }
    }
}

export function test_non_new_logger(t: &testing::T) {
    let mutable l = Logger {}
    l.set_output(&bytes::Buffer {})
    l.print("hello")
}

export function test_output_race(t: &testing::T) {
    let mutable b = bytes::Buffer {}
    let mutable l = new(&b, "", 0)
    let mutable wg = sync::WaitGroup {}
    wg.add(100)
    {
        let mutable i = 0
        while i < 100 {
            concurrently { function() {
                defer wg.done()
                l.set_flags(0)
                l.output(0, "")
            }() }
            i += 1
        }
    }
    wg.wait()
}

export function test_flag_and_prefix_setting(mutable t: &testing::T) {
    let mutable b = bytes::Buffer {}
    let mutable l = new(&b, "Test:", LSTD_FLAGS)
    let mutable f = l.flags()
    if f != LSTD_FLAGS {
        t.common.errorf("Flags 1: expected %x got %x", LSTD_FLAGS, f)
    }
    l.set_flags(f | LMICROSECONDS)
    f = l.flags()
    if f != LSTD_FLAGS | LMICROSECONDS {
        t.common.errorf("Flags 2: expected %x got %x", LSTD_FLAGS | LMICROSECONDS, f)
    }
    let mutable p = l.prefix()
    if p != "Test:" {
        t.common.errorf("Prefix: expected \"Test:\" got %q", p)
    }
    l.set_prefix("Reality:")
    p = l.prefix()
    if p != "Reality:" {
        t.common.errorf("Prefix: expected \"Reality:\" got %q", p)
    }
    l.print("hello")
    let pattern = "^Reality:" + RDATE + " " + RTIME + RMICROSECONDS + " hello\n"
    let (matched, err) = regexp::match(pattern, b.bytes())
    if err != nil {
        t.common.fatalf("pattern %q did not compile: %s", pattern, err)
    }
    if not matched {
        t.common.error("message did not match pattern")
    }
    b.reset()
    l.set_flags(0)
    l.set_prefix("\n")
    l.output(0, "")
    {
        let got = b.string()
        if got != "\n" {
            t.common.errorf("message mismatch:\ngot  %q\nwant %q", got, "\n")
        }
    }
}

export function test_utc_flag(mutable t: &testing::T) {
    let mutable b = strings::Builder {}
    let mutable l = new(&b, "Test:", LSTD_FLAGS)
    l.set_flags(LDATE | LTIME | LUTC)
    let mutable now = time::now().utc()
    l.print("hello")
    let mutable want = fmt::sprintf("Test:%d/%.2d/%.2d %.2d:%.2d:%.2d hello\n", now.year(), now.month(), now.day(), now.hour(), now.minute(), now.second())
    let got = b.string()
    if got == want {
        return
    }
    now = now.add(time::SECOND)
    want = fmt::sprintf("Test:%d/%.2d/%.2d %.2d:%.2d:%.2d hello\n", now.year(), now.month(), now.day(), now.hour(), now.minute(), now.second())
    if got == want {
        return
    }
    t.common.errorf("got %q; want %q", got, want)
}

export function test_empty_print_creates_line(mutable t: &testing::T) {
    let mutable b = strings::Builder {}
    let mutable l = new(&b, "Header:", LSTD_FLAGS)
    l.print()
    l.println("non-empty")
    let output = b.string()
    {
        let n = strings::count(output, "Header")
        if n != 2 {
            t.common.errorf("expected 2 headers, got %d", n)
        }
    }
    {
        let n = strings::count(output, "\n")
        if n != 2 {
            t.common.errorf("expected 2 lines, got %d", n)
        }
    }
}

export function test_discard(mutable t: &testing::T) {
    let mutable l = new(io::discard, "", 0)
    let s = strings::repeat("a", 102400)
    let c = testing::allocs_per_run(100, function() {
        l.printf("%s", s)
    })
    if c > 1 {
        t.common.errorf("got %v allocs, want at most 1", c)
    }
}

export function test_call_depth(mutable t: &testing::T) {
    if testing::short() {
        t.common.skip("skipping test in short mode")
    }
    testenv::must_have_exec(t)
    let (ep, err) = os::executable()
    if err != nil {
        t.common.fatalf("Executable failed: %v", err)
    }
    let tests: [struct { name: string, log: () -> unit }] = [struct { name: string, log: () -> unit } { name: "Fatal", log: function() {
        fatal("Fatal")
    } }, struct { name: string, log: () -> unit } { name: "Fatalf", log: function() {
        fatalf("Fatalf")
    } }, struct { name: string, log: () -> unit } { name: "Fatalln", log: function() {
        fatalln("Fatalln")
    } }, struct { name: string, log: () -> unit } { name: "Output", log: function() {
        output(1, "Output")
    } }, struct { name: string, log: () -> unit } { name: "Panic", log: function() {
        panic("Panic")
    } }, struct { name: string, log: () -> unit } { name: "Panicf", log: function() {
        panicf("Panicf")
    } }, struct { name: string, log: () -> unit } { name: "Panicln", log: function() {
        panicf("Panicln")
    } }, struct { name: string, log: () -> unit } { name: "Default.Fatal", log: function() {
        default().fatal("Default.Fatal")
    } }, struct { name: string, log: () -> unit } { name: "Default.Fatalf", log: function() {
        default().fatalf("Default.Fatalf")
    } }, struct { name: string, log: () -> unit } { name: "Default.Fatalln", log: function() {
        default().fatalln("Default.Fatalln")
    } }, struct { name: string, log: () -> unit } { name: "Default.Output", log: function() {
        default().output(1, "Default.Output")
    } }, struct { name: string, log: () -> unit } { name: "Default.Panic", log: function() {
        default().panic("Default.Panic")
    } }, struct { name: string, log: () -> unit } { name: "Default.Panicf", log: function() {
        default().panicf("Default.Panicf")
    } }, struct { name: string, log: () -> unit } { name: "Default.Panicln", log: function() {
        default().panicf("Default.Panicln")
    } }]
    let (_, _, mutable line, ok) = runtime::caller(0)
    if not ok {
        t.common.fatalf("runtime.Caller failed")
    }
    line -= tests.length() + 3
    for (i, tt) in tests {
        t.run(tt.name, function(mutable t: &testing::T) {
            // some of these calls uses os.Exit() to spawn a command and capture output
            const ENV_VAR = "LOGTEST_CALL_DEPTH"
            if os::getenv(ENV_VAR) == "1" {
                set_flags(LSHORTFILE)
                tt.log()
                os::exit(1)
            }
            let mutable cmd = testenv::command(t, ep, "-test.run=^" + regexp::quote_meta(t.common.name()) + "$", "-test.count=1")
            cmd.env = cmd.environ().appending(ENV_VAR + "=1")
            let (out, mutable err) = cmd.combined_output()
            {
                let (_, ok) = errors::as_type<&exec::ExitError>(err)
                if not ok {
                    t.common.fatalf("expected exec.ExitError: %v", err)
                }
            }
            let mutable first_line: [byte] = nil
            (_, first_line, err) = bufio::scan_lines(out, true)
            if err != nil {
                t.common.fatalf("failed to split line: %v", err)
            }
            let got = first_line as string
            let want = fmt::sprintf("log_test.go:%d: %s", line + i, tt.name)
            if got != want {
                t.common.errorf("output from %s() mismatch:\n\t got: %s\n\twant: %s", tt.name, got, want)
            }
        })
    }
}

export function benchmark_itoa(b: &testing::B) {
    let mutable dst = ([byte])::with_capacity(64)
    {
        let mutable i = 0
        while i < b.n {
            dst = dst[0..<0]
            itoa(&dst, 2015, 4)
            itoa(&dst, 1, 2)
            itoa(&dst, 30, 2)
            itoa(&dst, 12, 2)
            itoa(&dst, 56, 2)
            itoa(&dst, 0, 2)
            itoa(&dst, 987654, 6)
            i += 1
        }
    }
}

export function benchmark_println(mutable b: &testing::B) {
    const TEST_STRING = "test"
    let mutable buf = bytes::Buffer {}
    let mutable l = new(&buf, "", LSTD_FLAGS)
    b.report_allocs()
    {
        let mutable i = 0
        while i < b.n {
            buf.reset()
            l.println(TEST_STRING)
            i += 1
        }
    }
}

export function benchmark_println_no_flags(mutable b: &testing::B) {
    const TEST_STRING = "test"
    let mutable buf = bytes::Buffer {}
    let mutable l = new(&buf, "", 0)
    b.report_allocs()
    {
        let mutable i = 0
        while i < b.n {
            buf.reset()
            l.println(TEST_STRING)
            i += 1
        }
    }
}

// Discard is identical to io.Discard,
// but copied here to avoid the io.Discard optimization in Logger.
struct Discard {}

export function (Discard).write(p: [byte]) -> (integer, Error) {
    return (p.length(), nil)
}

export function benchmark_concurrent(b: &testing::B) {
    let mutable l = new(Discard {}, "prefix: ", LDATE | LTIME | LMICROSECONDS | LLONGFILE | LMSGPREFIX)
    let mutable group = sync::WaitGroup {}
    {
        let mutable i = runtime::num_cpu()
        while i > 0 {
            group.add(1)
            concurrently { function() {
                {
                    let mutable i = 0
                    while i < b.n {
                        l.output(0, "hello, world!")
                        i += 1
                    }
                }
                defer group.done()
            }() }
            i -= 1
        }
    }
    group.wait()
}

export function benchmark_discard(mutable b: &testing::B) {
    let mutable l = new(io::discard, "", LSTD_FLAGS | LSHORTFILE)
    b.report_allocs()
    {
        let mutable i = 0
        while i < b.n {
            l.printf("processing %d objects from bucket %q", 1234, "fizzbuzz")
            i += 1
        }
    }
}
