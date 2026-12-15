// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/internal/godebug/godebug_test.x
module godebug_test

import fmt
import internal.godebug as .
import internal.race
import internal.testenv
import os
import os.exec
import runtime.metrics
import slices
import strings
import testing
import internal.godebug as godebug_pkg

export function test_get(mutable t: &testing::T) {
    let foo = new("#foo")
    let tests: [struct { godebug: string, setting: &Setting, want: string }] = [
        struct { godebug: string, setting: &godebug_pkg::Setting, want: string } { godebug: "", setting: new("#"), want: "" },
        struct { godebug: string, setting: &godebug_pkg::Setting, want: string } { godebug: "", setting: foo, want: "" },
        struct { godebug: string, setting: &godebug_pkg::Setting, want: string } { godebug: "foo=bar", setting: foo, want: "bar" },
        struct { godebug: string, setting: &godebug_pkg::Setting, want: string } { godebug: "foo=bar,after=x", setting: foo, want: "bar" },
        struct { godebug: string, setting: &godebug_pkg::Setting, want: string } { godebug: "before=x,foo=bar,after=x", setting: foo, want: "bar" },
        struct { godebug: string, setting: &godebug_pkg::Setting, want: string } { godebug: "before=x,foo=bar", setting: foo, want: "bar" },
        struct { godebug: string, setting: &godebug_pkg::Setting, want: string } { godebug: ",,,foo=bar,,,", setting: foo, want: "bar" },
        struct { godebug: string, setting: &godebug_pkg::Setting, want: string } { godebug: "foodecoy=wrong,foo=bar", setting: foo, want: "bar" },
        struct { godebug: string, setting: &godebug_pkg::Setting, want: string } { godebug: "foo=", setting: foo, want: "" },
        struct { godebug: string, setting: &godebug_pkg::Setting, want: string } { godebug: "foo", setting: foo, want: "" },
        struct { godebug: string, setting: &godebug_pkg::Setting, want: string } { godebug: ",foo", setting: foo, want: "" },
        struct { godebug: string, setting: &godebug_pkg::Setting, want: string } { godebug: "foo=bar,baz", setting: new("#loooooooong"), want: "" }
    ]
    for tt in tests {
        t.setenv("GODEBUG", tt.godebug)
        let got = tt.setting.value()
        if got != tt.want {
            t.errorf("get(%q, %q) = %q; want %q", tt.godebug, tt.setting.name(), got, tt.want)
        }
    }
}

export function test_metrics(mutable t: &testing::T) {
    const NAME = "http2client"
    let mutable m: [metrics::Sample; 1] = ([metrics::Sample; 1])::zero()
    m[0].name = "/godebug/non-default-behavior/" + NAME + ":events"
    metrics::read(m[..])
    {
        let kind = m[0].value.kind()
        if kind != metrics::KIND_UINT64 {
            t.fatalf("NonDefault kind = %v, want uint64", kind)
        }
    }
    let mutable s = new(NAME)
    s.value()
    s.inc_non_default()
    s.inc_non_default()
    s.inc_non_default()
    metrics::read(m[..])
    {
        let kind = m[0].value.kind()
        if kind != metrics::KIND_UINT64 {
            t.fatalf("NonDefault kind = %v, want uint64", kind)
        }
    }
    {
        let count = m[0].value.uint64()
        if count != 3 {
            t.fatalf("NonDefault value = %d, want 3", count)
        }
    }
}

// test_panic_nil_race checks for a race in the runtime caused by use of runtime
// atomics (not visible to usual race detection) to install the counter for
// non-default panic(nil) semantics.  For #64649.
export function test_panic_nil_race(mutable t: &testing::T) {
    if not race::ENABLED {
        t.skip("Skipping test intended for use with -race.")
    }
    if os::getenv("GODEBUG") != "panicnil=1" {
        let mutable cmd = testenv::clean_cmd_env(testenv::command(t, testenv::executable(t), "-test.run=^TestPanicNilRace$", "-test.v", "-test.parallel=2", "-test.count=1"))
        cmd.env = cmd.env.appending("GODEBUG=panicnil=1")
        let (out, err) = cmd.combined_output()
        t.logf("output:\n%s", out)
        if err != nil {
            t.errorf("Was not expecting a crash")
        }
        return
    }
    let test = function(mutable t: &testing::T) {
        t.parallel()
        defer function() {
            recover()
        }()
        panic(nil)
    }
    t.run("One", test)
    t.run("Two", test)
}

export function test_cmd_bisect(mutable t: &testing::T) {
    testenv::must_have_go_run(t)
    let (out, mutable err) = exec::command(testenv::go_tool_path(t), "run", "cmd/vendor/golang.org/x/tools/cmd/bisect", "GODEBUG=buggy=1#PATTERN", os::args[0], "-test.run=^test_bisect_test_case$").combined_output()
    if err != nil {
        t.fatalf("exec bisect: %v\n%s", err, out)
    }
    let mutable want: [string] = nil
    let (src, _re_0_1) = os::read_file("godebug_test.x")
    err = _re_0_1
    if err != nil {
        t.fatal(err)
    }
    for (i, line) in strings::split(src as string, "\n") {
        if strings::contains(line, "BISECT" + " " + "BUG") {
            want = want.appending(fmt::sprintf("godebug_test.x:%d", i + 1))
        }
    }
    slices::sort(want)
    let mutable have: [string] = nil
    for line in strings::split(out as string, "\n") {
        if strings::contains(line, "godebug_test.x:") {
            have = have.appending(line[strings::last_index(line, "godebug_test.x:")..])
        }
    }
    slices::sort(have)
    if not slices::equal(have, want) {
        t.errorf("bad bisect output:\nhave %v\nwant %v\ncomplete output:\n%s", have, want, out as string)
    }
}

// This test does nothing by itself, but you can run
// bisect 'GODEBUG=buggy=1#PATTERN' go test -run='^TestBisectTestCase$'
// to see that the GODEBUG bisect support is working.
// TestCmdBisect above does exactly that.
export function test_bisect_test_case(mutable t: &testing::T) {
    let mutable s = new("#buggy")
    {
        let mutable i = 0
        while i < 10 {
            let a = s.value() == "1"
            let b = s.value() == "1"
            let c = s.value() == "1" // BISECT BUG
            let d = s.value() == "1" // BISECT BUG
            let e = s.value() == "1" // BISECT BUG
            if a {
                t.log("ok")
            }
            if b {
                t.log("ok")
            }
            if c {
                t.error("bug")
            }
            if d and e {
                t.error("bug")
            }
            i += 1
        }
    }
}

export function test_immutable(mutable t: &testing::T) {
    defer function(godebug: string) {
        os::setenv("GODEBUG", godebug)
    }(os::getenv("GODEBUG"))
    let mutable setting = new("fips140")
    let value = setting.value()
    os::setenv("GODEBUG", "fips140=off")
    if setting.value() != value {
        t.errorf("Value() changed after setting GODEBUG=fips140=off")
    }
    os::setenv("GODEBUG", "fips140=on")
    if setting.value() != value {
        t.errorf("Value() changed after setting GODEBUG=fips140=on")
    }
    os::setenv("GODEBUG", "fips140=")
    if setting.value() != value {
        t.errorf("Value() changed after setting GODEBUG=fips140=")
    }
    os::setenv("GODEBUG", "")
    if setting.value() != value {
        t.errorf("Value() changed after setting GODEBUG=")
    }
}
