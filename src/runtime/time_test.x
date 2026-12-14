// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/time_test.go
module runtime_test

import bytes
import encoding.binary
import errors
import internal.testenv
import os.exec
import reflect
import runtime
import testing
import time
import unsafe as _

//go:linkname test_fake_time runtime.TestFakeTime
export function test_fake_time(mutable t: &testing::T) {
    if runtime::GOOS == "windows" {
        t.skip("faketime not supported on windows")
    }
    testenv::must_internal_link(t, deadlock_build_types)
    t.parallel()
    let (exe, mutable err) = build_test_prog(t, "testfaketime", "-tags=faketime")
    if err != nil {
        t.fatal(err)
    }
    let mutable stdout = bytes::Buffer {}
    let mutable stderr = bytes::Buffer {}
    let mutable cmd = exec::command(exe)
    cmd.stdout = &stdout
    cmd.stderr = &stderr
    err = testenv::clean_cmd_env(cmd).run()
    if err != nil {
        t.fatalf("exit status: %v\n%s", err, stderr.string())
    }
    t.logf("raw stdout: %q", stdout.string())
    t.logf("raw stderr: %q", stderr.string())
    let (f1, err1) = parse_fake_time(stdout.bytes())
    if err1 != nil {
        t.fatal(err1)
    }
    let (f2, err2) = parse_fake_time(stderr.bytes())
    if err2 != nil {
        t.fatal(err2)
    }
    const TIME0 = 1257894000000000000
    let got: [[FakeTimeFrame]] = [f1, f2]
    let want: [[FakeTimeFrame]] = [[FakeTimeFrame { time: TIME0 + 1, data: "line 2\n" }, FakeTimeFrame { time: TIME0 + 1, data: "line 3\n" }, FakeTimeFrame { time: TIME0 + 1e9, data: "line 5\n" }, FakeTimeFrame { time: TIME0 + 1e9, data: "2009-11-10T23:00:01Z" }], [FakeTimeFrame { time: TIME0, data: "line 1\n" }, FakeTimeFrame { time: TIME0 + 2, data: "line 4\n" }]]
    if not reflect::deep_equal(want, got) {
        t.fatalf("want %v, got %v", want, got)
    }
}

struct FakeTimeFrame {
    time: uint64,
    data: string,
}

//go:linkname parse_fake_time runtime.parseFakeTime
function parse_fake_time(mutable x: [byte]) -> ([FakeTimeFrame], Error) {
    let mutable frames: [FakeTimeFrame] = nil
    while x.length() != 0 {
        if x.length() < 4 + 8 + 4 {
            return (nil, errors::new("truncated header"))
        }
        const MAGIC = "\x00\x00PB"
        if x[..<MAGIC.length()] as string != MAGIC {
            return (nil, errors::new("bad magic"))
        }
        x = x[MAGIC.length()..]
        let time = binary::big_endian.uint64(x)
        x = x[8..]
        let dlen = binary::big_endian.uint32(x)
        x = x[4..]
        let data = x[..<dlen] as string
        x = x[dlen..]
        frames = frames.appending(FakeTimeFrame { time: time, data: data })
    }
    return (frames, nil)
}

//go:linkname test_time_timer_type runtime.TestTimeTimerType
export function test_time_timer_type(mutable t: &testing::T) {
    let runtime_time_timer = reflect::type_of(runtime::TimeTimer {})
    let check = function(name: string, typ: reflect::Type) {
        let n1 = runtime_time_timer.num_field()
        let n2 = typ.num_field()
        if n1 != n2 + 1 {
            t.errorf("runtime.TimeTimer has %d fields, want %d (%s has %d fields)", n1, n2 + 1, name, n2)
            return
        }
        {
            let mutable i = 0
            while i < n2 {
                let f1 = runtime_time_timer.field(i)
                let f2 = typ.field(i)
                let t1 = f1.type
                let t2 = f2.type
                if t1 != t2 and not (t1.kind() == reflect::UNSAFE_POINTER and t2.kind() == reflect::CHAN) {
                    t.errorf("runtime.Timer field %s %v incompatible with %s field %s %v", f1.name, t1, name, f2.name, t2)
                }
                if f1.offset != f2.offset {
                    t.errorf("runtime.Timer field %s offset %d incompatible with %s field %s offset %d", f1.name, f1.offset, name, f2.name, f2.offset)
                }
                i += 1
            }
        }
    }
    check("time.Timer", reflect::type_of(time::Timer {}))
    check("time.Ticker", reflect::type_of(time::Ticker {}))
}
