// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/http/main_test.go
module http_test

import fmt
import io
import log
import net.http
import os
import runtime
import slices
import strings
import testing
import time

let quiet_log = log::new(io::discard, "", 0)

export function test_main(mutable m: &testing::M) {
    *http::max_write_wait_before_conn_reuse = 60 * time::MINUTE
    let v = m.run()
    if v == 0 and goroutine_leaked() {
        os::exit(1)
    }
    os::exit(v)
}

function interesting_goroutines() -> [string] {
    let mutable gs: [string] = nil
    let mutable buf = ([byte])::with_length(2 << 20)
    buf = buf[..<runtime::stack(buf, true)]
    for g in strings::split_seq(buf as string, "\n\n") {
        let (_, mutable stack, _) = strings::cut(g, "\n")
        stack = strings::trim_space(stack)
        if stack == "" or strings::contains(stack, "testing.(*M).before.func1") or strings::contains(stack, "os/signal.signal_recv") or strings::contains(stack, "created by net.startServer") or strings::contains(stack, "created by testing.RunTests") or strings::contains(stack, "closeWriteAndWait") or strings::contains(stack, "testing.Main(") or strings::contains(stack, "runtime.goexit") or strings::contains(stack, "created by runtime.gc") or strings::contains(stack, "interestingGoroutines") or strings::contains(stack, "runtime.MHeap_Scavenger") {
            continue
        }
        gs = gs.appending(stack)
    }
    slices::sort(gs)
    return gs
}

// Verify the other tests didn't leave any tasks running.
function goroutine_leaked() -> boolean {
    if testing::short() or running_benchmarks() {
        return false
    }
    let mutable stack_count: {string: integer} = nil
    {
        let mutable i = 0
        while i < 5 {
            let mutable n = 0
            stack_count = ({string: integer})::new()
            let gs = interesting_goroutines()
            for g in gs {
                stack_count[g] += 1
                n += 1
            }
            if n == 0 {
                return false
            }
            time::sleep(100 * time::MILLISECOND)
            i += 1
        }
    }
    fmt::fprintf(os::stderr, "Too many goroutines running after net/http test(s).\n")
    for (stack, count) in stack_count {
        fmt::fprintf(os::stderr, "%d instances of:\n%s\n", count, stack)
    }
    return true
}

// set_parallel marks t as a parallel test if we're in short mode
// (all.bash), but as a serial test otherwise. Using t.Parallel isn't
// compatible with the afterTest func in non-short mode.
function set_parallel(mutable t: &testing::T) {
    if strings::contains(t.common.name(), "HTTP2") {
        http::cond_skip_http2(t)
    }
    if testing::short() {
        t.parallel()
    }
}

function running_benchmarks() -> boolean {
    for (i, arg) in os::args {
        if strings::has_prefix(arg, "-test.bench=") and not strings::has_suffix(arg, "=") {
            return true
        }
        if arg == "-test.bench" and i < os::args.length() - 1 and os::args[i + 1] != "" {
            return true
        }
    }
    return false
}

let mutable leak_reported: boolean = false

function after_test(t: testing::TB) {
    (assert_as<&http::Transport>(http::default_transport)).close_idle_connections()
    if testing::short() {
        return
    }
    if leak_reported {
        return
    }
    leak_reported = true
    let mutable bad: string = ""
    let bad_substring = {
        ").readLoop(": "a Transport",
        ").writeLoop(": "a Transport",
        "created by net/http/httptest.(*Server).Start": "an httptest.Server",
        "timeoutHandler": "a TimeoutHandler",
        "net.(*netFD).connect(": "a timing out dial",
        ").noteClientGone(": "a closenotifier sender",
    }
    let mutable stacks: string = ""
    {
        let mutable i = 0
        while i < 2500 {
            bad = ""
            stacks = strings::join(interesting_goroutines(), "\n\n")
            for (substr, what) in bad_substring {
                if strings::contains(stacks, substr) {
                    bad = what
                }
            }
            if bad == "" {
                leak_reported = false
                return
            }
            time::sleep(1 * time::MILLISECOND)
            i += 1
        }
    }
    t.errorf("Test appears to have leaked %s:\n%s", bad, stacks)
}

// wait_condition waits for fn to return true,
// checking immediately and then at exponentially increasing intervals.
function wait_condition(t: testing::TB, mutable delay: time::Duration, fn: (time::Duration) -> boolean) {
    t.helper()
    let start = time::now()
    let mutable since: time::Duration = 0
    while not fn(since) {
        time::sleep(delay)
        delay = 2 * delay - delay / 2
        since = time::since(start)
    }
}
