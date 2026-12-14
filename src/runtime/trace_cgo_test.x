// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build cgo

// Translated from go1.27.5 src/runtime/trace_cgo_test.go
module runtime_test

import bytes
import fmt
import internal.race
import internal.testenv
import internal.trace
import io
import os
import runtime
import strings
import testing
import unsafe as _

//go:linkname test_trace_unwind_cgo runtime.TestTraceUnwindCGO
// test_trace_unwind_cgo verifies that trace events emitted in cgo callbacks
// produce the same stack traces and don't cause any crashes regardless of
// tracefpunwindoff being set to 0 or 1.
export function test_trace_unwind_cgo(mutable t: &testing::T) {
    if *flag_quick {
        t.skip("-quick")
    }
    testenv::must_have_go_build(t)
    if runtime::GOOS == "freebsd" and race::ENABLED {
        t.skipf("race + cgo freebsd not supported. See https://go.dev/issue/73788.")
    }
    t.parallel()
    let (exe, err) = build_test_prog(t, "testprogcgo")
    if err != nil {
        t.fatal(err)
    }
    let want_logs = ["goCalledFromC", "goCalledFromCThread"]
    let mutable logs = ({string: &trace::Event})::new()
    for category in want_logs {
        logs[category] = nil
    }
    for tracefpunwindoff in [1, 0] {
        let env = fmt::sprintf("GODEBUG=tracefpunwindoff=%d", tracefpunwindoff)
        let got = run_built_test_prog(t, exe, "Trace", env)
        let (prefix, trace_path, found) = strings::cut(got, ":")
        if not found or prefix != "trace path" {
            t.fatalf("unexpected output:\n%s\n", got)
        }
        defer os::remove(trace_path)
        let (trace_data, err) = os::read_file(trace_path)
        if err != nil {
            t.fatalf("failed to read trace: %s", err)
        }
        for category in logs.keys() {
            let mutable event = must_find_log_v2(t, bytes::new_reader(trace_data), category)
            {
                let want_event = logs[category]
                if want_event == nil {
                    logs[category] = &event
                } else {
                    {
                        let got = dump_stack_v2(&event)
                        let want = dump_stack_v2(want_event)
                        if got != want {
                            t.errorf("%q: got stack:\n%s\nwant stack:\n%s\n", category, got, want)
                        }
                    }
                }
            }
        }
    }
}

//go:linkname must_find_log_v2 runtime.mustFindLogV2
function must_find_log_v2(mutable t: &testing::T, trc: io::Reader, category: string) -> trace::Event {
    let (mutable r, err) = trace::new_reader(trc)
    if err != nil {
        t.fatalf("bad trace: %v", err)
    }
    let mutable candidates: [trace::Event] = nil
    loop {
        let (ev, err) = r.read_event()
        if err == io::eof {
            break
        }
        if err != nil {
            t.fatalf("failed to parse trace: %v", err)
        }
        if ev.kind() == trace::EVENT_LOG and ev.log().category == category {
            candidates = candidates.appending(ev)
        }
    }
    if candidates.length() == 0 {
        t.fatalf("could not find log with category: %q", category)
    } else if candidates.length() > 1 {
        t.fatalf("found more than one log with category: %q", category)
    }
    return candidates[0]
}

//go:linkname dump_stack_v2 runtime.dumpStackV2
// dump_stack_v2 returns e.Stack() as a string.
function dump_stack_v2(e: &trace::Event) -> string {
    let mutable buf = bytes::Buffer {}
    for f in e.stack().frames() {
        let file = strings::trim_prefix(f.file, runtime::goroot())
        fmt::fprintf(&buf, "%s\n\t%s:%d\n", f.func, file, f.line)
    }
    return buf.string()
}
