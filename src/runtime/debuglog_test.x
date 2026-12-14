// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// TODO(austin): All of these tests are skipped if the debuglog build
// tag isn't provided. That means we basically never test debuglog.
// There are two potential ways around this:
//
// 1. Make these tests re-build the runtime test with the debuglog
// build tag and re-invoke themselves.
//
// 2. Always build the whole debuglog infrastructure and depend on
// linker dead-code elimination to drop it. This is easy for dlog()
// since there won't be any calls to it. For printDebugLog, we can
// make panic call a wrapper that is call printDebugLog if the
// debuglog build tag is set, or otherwise do nothing. Then tests
// could call printDebugLog directly. This is the right answer in
// principle, but currently our linker reads in all symbols
// regardless, so this would slow down and bloat all links. If the
// linker gets more efficient about this, we should revisit this
// approach.

// Translated from go1.27.5 src/runtime/debuglog_test.go
module runtime_test

import fmt
import regexp
import runtime
import strings
import sync
import testing
import unsafe as _

//go:linkname skip_debug_log runtime.skipDebugLog
function skip_debug_log(mutable t: &testing::T) {
    if runtime::dlog_enabled {
        t.skip("debug log tests disabled to avoid collisions with real debug logs")
    }
}

//go:linkname dlog_canonicalize runtime.dlogCanonicalize
function dlog_canonicalize(mutable x: string) -> string {
    let mutable begin = regexp::must_compile("(?m)^>> begin log \\d+ <<\\n")
    x = begin.replace_all_string(x, "")
    let mutable prefix = regexp::must_compile("(?m)^\\[[^]]+\\]")
    x = prefix.replace_all_string(x, "[]")
    return x
}

//go:linkname test_debug_log runtime.TestDebugLog
export function test_debug_log(mutable t: &testing::T) {
    skip_debug_log(t)
    runtime::reset_debug_log()
    runtime::dlog().s("testing").end()
    let got = dlog_canonicalize(runtime::dump_debug_log())
    {
        let want = "[] testing\n"
        if got != want {
            t.fatalf("want %q, got %q", want, got)
        }
    }
}

//go:linkname test_debug_log_types runtime.TestDebugLogTypes
export function test_debug_log_types(mutable t: &testing::T) {
    skip_debug_log(t)
    runtime::reset_debug_log()
    let var_string = strings::repeat("a", 4)
    runtime::dlog().b(true).b(false).i(-42).i16(0x7fff).u64(~(0 as uint64)).hex(0xfff).p(nil).s(var_string).s("const string").end()
    let got = dlog_canonicalize(runtime::dump_debug_log())
    {
        let want = "[] true false -42 32767 18446744073709551615 0xfff 0x0 aaaa const string\n"
        if got != want {
            t.fatalf("want %q, got %q", want, got)
        }
    }
}

//go:linkname test_debug_log_sym runtime.TestDebugLogSym
export function test_debug_log_sym(mutable t: &testing::T) {
    skip_debug_log(t)
    runtime::reset_debug_log()
    let (pc, _, _, _) = runtime::caller(0)
    runtime::dlog().pc(pc).end()
    let got = dlog_canonicalize(runtime::dump_debug_log())
    let mutable want = regexp::must_compile("\\[\\] 0x[0-9a-f]+ \\[runtime_test\\.TestDebugLogSym\\+0x[0-9a-f]+ .*/debuglog_test\\.go:[0-9]+\\]\\n")
    if not want.match_string(got) {
        t.fatalf("want matching %s, got %q", want, got)
    }
}

//go:linkname test_debug_log_interleaving runtime.TestDebugLogInterleaving
export function test_debug_log_interleaving(mutable t: &testing::T) {
    skip_debug_log(t)
    runtime::reset_debug_log()
    let n1 = runtime::count_debug_log()
    t.logf("number of log shards at start: %d", n1)
    const LIMIT = 1000
    const CONCURRENCY = 10
    let mutable wg = sync::WaitGroup {}
    let mutable i = 0
    let mutable chans = ([Channel<boolean>])::with_length(CONCURRENCY)
    for gid in 0..<CONCURRENCY {
        chans[gid] = Channel<boolean>::new()
        wg.add(1)
        concurrently { function() {
            defer wg.done()
            let mutable log: &runtime::Dlogger = any::zero()
            loop {
                chans[gid].receive()
                if log != nil {
                    log.end()
                }
                let next = chans[(gid + 1) % chans.length()]
                if i >= LIMIT {
                    next.close()
                    break
                }
                log = runtime::dlog().i(i)
                i += 1
                next.send(true)
            }
        }() }
    }
    chans[0].send(true)
    wg.wait()
    let got_full = runtime::dump_debug_log()
    let got = dlog_canonicalize(got_full)
    let n2 = runtime::count_debug_log()
    t.logf("number of log shards at end: %d", n2)
    if n2 < CONCURRENCY {
        t.errorf("created %d log shards, expected >= %d", n2, CONCURRENCY)
    }
    let mutable want = strings::Builder {}
    {
        let mutable i = 0
        while i < LIMIT {
            fmt::fprintf(&want, "[] %d\n", i)
            i += 1
        }
    }
    if got != want.string() {
        t.fatalf("want %q, got (uncanonicalized) %q", want.string(), got_full)
    }
}

//go:linkname test_debug_log_wraparound runtime.TestDebugLogWraparound
export function test_debug_log_wraparound(mutable t: &testing::T) {
    skip_debug_log(t)
    runtime::lock_os_thread()
    defer runtime::unlock_os_thread()
    runtime::reset_debug_log()
    let long_string = strings::repeat("a", 128)
    let mutable want = strings::Builder {}
    {
        let mutable i = 0
        let mutable j = 0
        while j < 2 * runtime::debug_log_bytes {
            runtime::dlog().i(i).s(long_string).end()
            fmt::fprintf(&want, "[] %d %s\n", i, long_string)
            (i, j) = (i + 1, j + long_string.length())
        }
    }
    let mutable log = runtime::dump_debug_log()
    let mutable lost = regexp::must_compile("^>> begin log \\d+; lost first \\d+KB <<\\n")
    if not lost.match_string(log) {
        t.fatalf("want matching %s, got %q", lost, log)
    }
    let idx = lost.find_string_index(log)
    log = dlog_canonicalize(log[idx[1]..])
    if not strings::has_suffix(want.string(), log) {
        t.fatalf("wrong suffix:\n%s", log)
    }
}

//go:linkname test_debug_log_long_string runtime.TestDebugLogLongString
export function test_debug_log_long_string(mutable t: &testing::T) {
    skip_debug_log(t)
    runtime::reset_debug_log()
    let long_string = strings::repeat("a", runtime::debug_log_string_limit + 1)
    runtime::dlog().s(long_string).end()
    let got = dlog_canonicalize(runtime::dump_debug_log())
    let want = "[] " + strings::repeat("a", runtime::debug_log_string_limit) + " ..(1 more bytes)..\n"
    if got != want {
        t.fatalf("want %q, got %q", want, got)
    }
}
