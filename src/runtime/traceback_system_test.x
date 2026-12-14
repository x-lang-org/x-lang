// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/traceback_system_test.go
module runtime_test

import bytes
import fmt
import internal.testenv
import io
import os
import path.filepath
import reflect
import runtime
import runtime.debug
import strconv
import strings
import testing
import unsafe as _

//go:linkname crash_via_panic runtime.crashViaPanic
// This is the entrypoint of the child process used by
// TestTracebackSystem/panic. It prints a crash report to stdout.
function crash_via_panic() {
    debug::set_traceback("system")
    write_sentinel(os::stdout)
    debug::set_crash_output(os::stdout, debug::CrashOptions {})
    concurrently { function() {
        child1()
    }() }
    wait race {
    }
}

//go:linkname crash_via_trap runtime.crashViaTrap
// This is the entrypoint of the child process used by
// TestTracebackSystem/trap. It prints a crash report to stdout.
function crash_via_trap() {
    debug::set_traceback("system")
    write_sentinel(os::stdout)
    debug::set_crash_output(os::stdout, debug::CrashOptions {})
    concurrently { function() {
        trap1()
    }() }
    wait race {
    }
}

function child1() {
    child2()
}

function child2() {
    child3()
}

function child3() {
    child4()
}

function child4() {
    child5()
}

//go:noinline
function child5() {
    child6bad()
    child6()
}

//go:noinline
function child6bad() {
}

//go:noinline
function child6() {
    child7()
    child7bad()
}

//go:noinline
function child7bad() {
}

//go:noinline
function child7() {
    let pcs: [uintptr; 16] = ([uintptr; 16])::zero()
    let n = runtime::callers(1, pcs[..])
    fmt::fprintf(os::stderr, "Callers: %#x\n", pcs[..<n])
    io::write_string(os::stderr, format_stack(pcs[..<n]))
    panic("oops")
}

function trap1() {
    trap2()
}

//go:linkname sink_ptr runtime.sinkPtr
let mutable sink_ptr: &integer

function trap2() {
    trap3(sink_ptr)
}

function trap3(mutable i: &integer) {
    *i = 42
}

//go:linkname test_traceback_system runtime.TestTracebackSystem
// test_traceback_system tests that the syntax of crash reports produced
// by GOTRACEBACK=system (see traceback2) contains a complete,
// parseable list of program counters for the running task that
// can be parsed and fed to runtime.CallersFrames to obtain accurate
// information about the logical call stack, even in the presence of
// inlining.
// The test is a distillation of the crash monitor in
// golang.org/x/telemetry/crashmonitor.
export function test_traceback_system(mutable t: &testing::T) {
    testenv::must_have_exec(t)
    if runtime::GOOS == "android" {
        t.skip("Can't read source code for this file on Android")
    }
    let tests: [struct { name: string, want: string }] = [struct { name: string, want: string } { name: "panic", want: "redacted.go:0: runtime.gopanic\ntraceback_system_test.go:100: runtime_test.child7: \tpanic(\"oops\")\ntraceback_system_test.go:83: runtime_test.child6: \tchild7() // appears in stack trace\ntraceback_system_test.go:74: runtime_test.child5: \tchild6() // appears in stack trace\ntraceback_system_test.go:68: runtime_test.child4: \tchild5()\ntraceback_system_test.go:64: runtime_test.child3: \tchild4()\ntraceback_system_test.go:60: runtime_test.child2: \tchild3()\ntraceback_system_test.go:56: runtime_test.child1: \tchild2()\ntraceback_system_test.go:35: runtime_test.crashViaPanic.func1: \t\tchild1()\nredacted.go:0: runtime.goexit\n" }, struct { name: string, want: string } { name: "trap", want: "redacted.go:0: runtime.gopanic\nredacted.go:0: runtime.panicmem\nredacted.go:0: runtime.sigpanic\ntraceback_system_test.go:114: runtime_test.trap3: \t*i = 42\ntraceback_system_test.go:110: runtime_test.trap2: \ttrap3(sinkPtr)\ntraceback_system_test.go:104: runtime_test.trap1: \ttrap2()\ntraceback_system_test.go:50: runtime_test.crashViaTrap.func1: \t\ttrap1()\nredacted.go:0: runtime.goexit\n" }]
    for tc in tests {
        t.run(tc.name, function(mutable t: &testing::T) {
            let (exe, mutable err) = os::executable()
            if err != nil {
                t.fatal(err)
            }
            let mutable cmd = testenv::command(t, exe)
            cmd.env = cmd.environ().appending(ENTRYPOINT_VAR + "=" + tc.name)
            let mutable stdout = bytes::Buffer {}
            let mutable stderr = bytes::Buffer {}
            cmd.stdout = &stdout
            cmd.stderr = &stderr
            cmd.run()
            t.logf("stderr:\n%s\nstdout: %s\n", stderr.bytes(), stdout.bytes())
            let crash = stdout.string()
            if strings::count(crash, "\n") < 2 {
                t.fatalf("child process did not produce a crash report")
            }
            let mutable pcs: [uintptr] = nil
            (pcs, err) = parse_stack_p_cs(crash)
            if err != nil {
                t.fatal(err)
            }
            let got = format_stack(pcs)
            if strings::trim_space(got) != strings::trim_space(tc.want) {
                t.errorf("got:\n%swant:\n%s", got, tc.want)
            }
        })
    }
}

//go:linkname parse_stack_p_cs runtime.parseStackPCs
// parse_stack_p_cs parses the parent process's program counters for the
// first running task out of a GOTRACEBACK=system traceback,
// adjusting them so that they are valid for the child process's text
// segment.
// This function returns only program counter values, ensuring that
// there is no possibility of strings from the crash report (which may
// contain PII) leaking into the telemetry system.
// (Copied from golang.org/x/telemetry/crashmonitor.parseStackPCs.)
function parse_stack_p_cs(crash: string) -> ([uintptr], Error) {
    let get_symbol = function(line: string) -> (string, Error) {
        let mutable prev: character = '\0'
        for (i, c) in line {
            if line[i] != '(' {
                prev = c
                continue
            }
            if prev == '.' {
                prev = c
                continue
            }
            return (line[..<i], nil)
        }
        return ("", fmt::errorf("no symbol for stack frame: %s", line))
    }
    let get_pc = function(line: string) -> (uint64, Error) {
        let (_, pcstr, ok) = strings::cut(line, " pc=")
        if not ok {
            return (0, fmt::errorf("no pc= for stack frame: %s", line))
        }
        return strconv::parse_uint(pcstr, 0, 64)
    }
    let mutable pcs: [uintptr] = nil
    let mutable parent_sentinel: uint64 = 0
    let child_sentinel = sentinel()
    let mutable on = false
    let lines = strings::split(crash, "\n")
    let mutable sym_line = true
    let mutable curr_symbol: string = ""
    let mutable prev_symbol: string = ""
    {
        let mutable i = 0
        while i < lines.length() {
            let line = lines[i]
            if parent_sentinel == 0 and strings::has_prefix(line, "sentinel ") {
                let (_, err) = fmt::sscanf(line, "sentinel %x", &parent_sentinel)
                if err != nil {
                    return (nil, fmt::errorf("can't read sentinel line"))
                }
                i += 1
                continue
            }
            if not on {
                if strings::has_prefix(line, "goroutine ") and strings::contains(line, " [running]:") {
                    on = true
                    if parent_sentinel == 0 {
                        return (nil, fmt::errorf("no sentinel value in crash report"))
                    }
                }
                i += 1
                continue
            }
            if line == "" {
                break
            }
            if strings::has_prefix(line, "created by ") {
                break
            }
            if sym_line {
                let mutable err: Error = nil
                (curr_symbol, err) = get_symbol(line)
                if err != nil {
                    return (nil, fmt::errorf("error extracting symbol: %v", err))
                }
                sym_line = false
            } else {
                let (mutable pc, err) = get_pc(line)
                if err != nil {
                    curr_symbol = ""
                    sym_line = true
                    i += 1
                    continue
                }
                pc = pc - parent_sentinel + child_sentinel
                if prev_symbol == "runtime.sigpanic" {
                    pc += 1
                }
                pcs = pcs.appending(pc as uintptr)
                prev_symbol = curr_symbol
                curr_symbol = ""
                sym_line = true
            }
            i += 1
        }
    }
    return (pcs, nil)
}

// The sentinel function returns its address. The difference between
// this value as observed by calls in two different processes of the
// same executable tells us the relative offset of their text segments.
// It would be nice if SetCrashOutput took care of this as it's fiddly
// and likely to confuse every user at first.
function sentinel() -> uint64 {
    return reflect::value_of(sentinel).pointer() as uint64
}

//go:linkname write_sentinel runtime.writeSentinel
function write_sentinel(out: io::Writer) {
    fmt::fprintf(out, "sentinel %x\n", sentinel())
}

//go:linkname format_stack runtime.formatStack
// format_stack formats a stack of PC values using the symbol table,
// redacting information that cannot be relied upon in the test.
function format_stack(pcs: [uintptr]) -> string {
    // When debugging, show file/line/content of files other than this one.
    const DEBUG = false
    let mutable buf = strings::Builder {}
    let mutable i = 0
    let mutable frames = runtime::callers_frames(pcs)
    loop {
        let (fr, more) = frames.next()
        if DEBUG {
            fmt::fprintf(&buf, "pc=%x ", pcs[i])
            i += 1
        }
        {
            let base = filepath::base(fr.file)
            if base == "traceback_system_test.go" or DEBUG {
                let (content, err) = os::read_file(fr.file)
                if err != nil {
                    panic(err)
                }
                let lines = bytes::split(content, "\n" as [byte])
                fmt::fprintf(&buf, "%s:%d: %s: %s\n", base, fr.line, fr.function, lines[fr.line - 1])
            } else {
                fmt::fprintf(&buf, "redacted.go:0: %s\n", fr.function)
            }
        }
        if not more {
            break
        }
    }
    return buf.string()
}
