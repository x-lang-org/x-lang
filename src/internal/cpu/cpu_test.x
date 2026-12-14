// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/cpu/cpu_test.go
module cpu_test

import internal.cpu as .
import internal.godebug
import internal.testenv
import os.exec
import runtime
import testing

export function must_have_debug_options_support(mutable t: &testing::T) {
    when runtime::GOOS is {
        "aix" | "darwin" | "ios" | "dragonfly" | "freebsd" | "netbsd" | "openbsd" | "illumos" | "solaris" | "linux" => {
        }
        _ => {
            t.common.skipf("skipping test: cpu feature options not supported by OS")
        }
    }
}

export function must_support_feature_detection(t: &testing::T) {
}

function run_debug_options_test(mutable t: &testing::T, test: string, options: string) {
    must_have_debug_options_support(t)
    let env = "GODEBUG=" + options
    let mutable cmd = exec::command(testenv::executable(t), "-test.run=^" + test + "$")
    cmd.env = cmd.env.appending(env)
    let (output, err) = cmd.combined_output()
    if err != nil {
        t.common.fatalf("%s with %s: run failed: %v output:\n%s\n", test, env, err, output as string)
    }
}

export function test_disable_all_capabilities(t: &testing::T) {
    must_support_feature_detection(t)
    run_debug_options_test(t, "TestAllCapabilitiesDisabled", "cpu.all=off")
}

export function test_all_capabilities_disabled(mutable t: &testing::T) {
    must_have_debug_options_support(t)
    if godebug::new("#cpu.all").value() != "off" {
        t.common.skipf("skipping test: GODEBUG=cpu.all=off not set")
    }
    for (_, o) in options {
        let want = false
        {
            let got = *o.feature
            if got != want {
                t.common.errorf("%v: expected %v, got %v", o.name, want, got)
            }
        }
    }
}
