// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/trace/internal/tracev1/parser_test.go
module tracev1

import bytes
import internal.trace.version
import os
import path.filepath
import strings
import testing

export function test_corrupted_inputs(mutable t: &testing::T) {
    let tests = [
        "gotrace\x00\x020", "gotrace\x00Q00\x020", "gotrace\x00T00\x020", "gotrace\x00\xc3\x0200",
        "go 1.5 trace\x00\x00\x00\x00\x020", "go 1.5 trace\x00\x00\x00\x00Q00\x020",
        "go 1.5 trace\x00\x00\x00\x00T00\x020", "go 1.5 trace\x00\x00\x00\x00\xc3\x0200"
    ]
    for data in tests {
        let (mutable res, err) = parse(strings::new_reader(data), 5)
        if err == nil or res.events.len() != 0 or res.stacks != nil {
            t.common.fatalf("no error on input: %q", data)
        }
    }
}

export function test_parse_canned(mutable t: &testing::T) {
    let (files, err) = os::read_dir("./testdata")
    if err != nil {
        t.common.fatalf("failed to read ./testdata: %v", err)
    }
    for f in files {
        let (info, mutable err) = f.info()
        if err != nil {
            t.common.fatal(err)
        }
        if testing::short() and info.size() > 10000 {
            continue
        }
        let name = filepath::join("./testdata", f.name())
        let mutable data: [byte] = nil
        (data, err) = os::read_file(name)
        if err != nil {
            t.common.fatal(err)
        }
        let r = bytes::new_reader(data)
        let mutable v: version::Version = 0
        (v, err) = version::read_header(r)
        if err != nil {
            t.common.errorf("failed to parse good trace %s: %s", f.name(), err)
        }
        let mutable trace = Trace {}
        (trace, err) = parse(r, v)
        when {
            strings::has_suffix(f.name(), "_good") => {
                if err != nil {
                    t.common.errorf("failed to parse good trace %v: %v", f.name(), err)
                }
                check_trace(t, v as integer, trace)
            }
            strings::has_suffix(f.name(), "_unordered") => {
                if err != err_time_order {
                    t.common.errorf("unordered trace is not detected %v: %v", f.name(), err)
                }
            }
            _ => {
                t.common.errorf("unknown input file suffix: %v", f.name())
            }
        }
    }
}

// check_trace walks over a good trace and makes a bunch of additional checks
// that may not cause the parser to outright fail.
function check_trace(mutable t: &testing::T, ver: integer, mutable res: Trace) {
    {
        let mutable i = 0
        while i < res.events.len() {
            let ev = res.events.ptr(i)
            if ver >= 21 {
                if ev.type == EV_STW_START and res.strings[ev.args[0]] == "unknown" {
                    t.common.errorf("found unknown STW event; update stwReasonStrings?")
                }
            }
            i += 1
        }
    }
}

export function test_buckets(mutable t: &testing::T) {
    let mutable evs = Events {}
    const N = EVENTS_BUCKET_SIZE * 3 + 123
    {
        let mutable i = 0
        while i < N {
            evs.append(Event { ts: i as Timestamp })
            i += 1
        }
    }
    {
        let n = evs.buckets.length()
        if n != 4 {
            t.common.fatalf("got %d buckets, want %d", n, 4)
        }
    }
    {
        let n = evs.len()
        if n != N {
            t.common.fatalf("got %d events, want %d", n, N)
        }
    }
    let mutable n: integer = 0
    evs.all()(function(ev: &Event) -> boolean {
        n += 1
        return true
    })
    if n != N {
        t.common.fatalf("iterated over %d events, expected %d", n, N)
    }
    const CONSUME = EVENTS_BUCKET_SIZE + 50
    {
        let mutable i = 0
        while i < CONSUME {
            {
                let (_, ok) = evs.pop()
                if not ok {
                    t.common.fatalf("iteration failed after %d events", i)
                }
            }
            i += 1
        }
    }
    if evs.buckets[0] != nil {
        t.common.fatalf("expected first bucket to have been dropped")
    }
    for (i, b) in evs.buckets[1..] {
        if b == nil {
            t.common.fatalf("expected bucket %d to be non-nil", i + 1)
        }
    }
    {
        let n = evs.len()
        if n != N - CONSUME {
            t.common.fatalf("got %d remaining elements, expected %d", n, N - CONSUME)
        }
    }
    let ev = evs.ptr(0)
    if ev.ts != CONSUME {
        t.common.fatalf("got event %d, expected %d", ev.ts as integer, CONSUME)
    }
    loop {
        let (_, ok) = evs.pop()
        if not ok {
            break
        }
    }
    for (i, b) in evs.buckets {
        if b != nil {
            t.common.fatalf("expected bucket %d to be nil", i)
        }
    }
}
