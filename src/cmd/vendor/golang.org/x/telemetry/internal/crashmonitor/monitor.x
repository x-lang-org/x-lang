// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/telemetry/internal/crashmonitor/monitor.go
module crashmonitor

import bytes
import fmt
import io
import log
import os
import reflect
import runtime.debug
import strconv
import strings
import "golang.org/x/telemetry/internal/counter"

// parent sets up the parent side of the crashmonitor. It requires
// exclusive use of a writable pipe connected to the child process's stdin.
export function parent(pipe: &os::File) {
    write_sentinel(pipe)
    debug::set_traceback("system")
    debug::set_crash_output(pipe, debug::CrashOptions {})
}

// child runs the part of the crashmonitor that runs in the child process.
// It expects its stdin to be connected via a pipe to the parent which has
// run Parent.
export function child() {
    let (data, mutable err) = io::read_all(os::stdin)
    if err != nil {
        log::fatalf("failed to read from input pipe: %v", err)
    }
    if bytes::count(data, "\n" as [byte]) < 2 {
        child_exit_hook()
        os::exit(0)
    }
    log::printf("parent reported crash:\n%s", data)
    let mutable name: string = ""
    (name, err) = telemetry_counter_name(data)
    if err != nil {
        increment_counter("crash/malformed")
        let (mutable f, err) = os::create_temp(os::temp_dir(), "*.crash")
        if err != nil {
            log::fatal(err)
        }
        {
            let (_, err) = f.write(data)
            if err != nil {
                log::fatal(err)
            }
        }
        {
            let err = f.close()
            if err != nil {
                log::fatal(err)
            }
        }
        log::printf("failed to report crash to telemetry: %v", err)
        log::fatalf("crash report saved at %s", f.name())
    }
    increment_counter(name)
    child_exit_hook()
    log::fatalf("telemetry crash recorded")
}

let increment_counter = function(name: string) {
    counter::new(name).inc()
}

let child_exit_hook = function() {
}

// The sentinel function returns its address. The difference between
// this value as observed by calls in two different processes of the
// same executable tells us the relative offset of their text segments.
// It would be nice if SetCrashOutput took care of this as it's fiddly
// and likely to confuse every user at first.
function sentinel() -> uint64 {
    return reflect::value_of(sentinel).pointer() as uint64
}

function write_sentinel(out: io::Writer) {
    fmt::fprintf(out, "sentinel %x\n", sentinel())
}

// telemetry_counter_name parses a crash report produced by the Go
// runtime, extracts the stack of the first runnable task,
// converts each line into telemetry form ("symbol:relative-line"),
// and returns this as the name of a counter.
function telemetry_counter_name(crash: [byte]) -> (string, Error) {
    let (mutable pcs, err) = parse_stack_p_cs(crash as string)
    if err != nil {
        return ("", err)
    }
    pcs = pcs[..<min(pcs.length(), 16)]
    if pcs.length() == 0 {
        return ("crash/no-running-goroutine", nil)
    }
    // This string appears at the start of all
    // crashmonitor-generated counter names.
    // It is tempting to expose this as a parameter of Start, but
    // it is not without risk. What value should most programs
    // provide? There's no point giving the name of the executable
    // as this is already recorded by telemetry. What if the
    // application runs in multiple modes? Then it might be useful
    // to record the mode. The problem is that an application with
    // multiple modes probably doesn't know its mode by line 1 of
    // main.main: it might require flag or argument parsing, or
    // even validation of an environment variable, and we really
    // want to steer users aware from any logic before Start. The
    // flags and arguments will be wrong in the child process, and
    // every extra conditional branch creates a risk that the
    // recursively executed child program will behave not like the
    // monitor but like the application. If the child process
    // exits before calling Start, then the parent application
    // will not have a monitor, and its crash reports will be
    // discarded (written in to a pipe that is never read).
    // So for now, we use this constant string.
    const PREFIX = "crash/crash"
    return (counter::encode_stack(pcs, PREFIX), nil)
}

// parse_stack_p_cs parses the parent process's program counters for the
// first running task out of a GOTRACEBACK=system traceback,
// adjusting them so that they are valid for the child process's text
// segment.
// This function returns only program counter values, ensuring that
// there is no possibility of strings from the crash report (which may
// contain PII) leaking into the telemetry system.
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
