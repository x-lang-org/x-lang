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
import unsafe as _

//go:linkname must_have_debug_options_support internal/cpu.MustHaveDebugOptionsSupport
export function must_have_debug_options_support(mutable t: &testing::T) {
    when runtime::GOOS is {
        "aix" | "darwin" | "ios" | "dragonfly" | "freebsd" | "netbsd" | "openbsd" | "illumos" | "solaris" | "linux" => {
        }
        _ => {
            t.skipf("skipping test: cpu feature options not supported by OS")
        }
    }
}

//go:linkname must_support_feature_detection internal/cpu.MustSupportFeatureDetection
export function must_support_feature_detection(t: &testing::T) {
}

//go:linkname run_debug_options_test internal/cpu.runDebugOptionsTest
function run_debug_options_test(mutable t: &testing::T, test: string, options: string) {
    must_have_debug_options_support(t)
    let env = "GODEBUG=" + options
    let mutable cmd = exec::command(testenv::executable(t), "-test.run=^" + test + "$")
    cmd.env = cmd.env.appending(env)
    let (output, err) = cmd.combined_output()
    if err != nil {
        t.fatalf("%s with %s: run failed: %v output:\n%s\n", test, env, err, output as string)
    }
}

//go:linkname test_disable_all_capabilities internal/cpu.TestDisableAllCapabilities
export function test_disable_all_capabilities(t: &testing::T) {
    must_support_feature_detection(t)
    run_debug_options_test(t, "TestAllCapabilitiesDisabled", "cpu.all=off")
}

//go:linkname test_all_capabilities_disabled internal/cpu.TestAllCapabilitiesDisabled
export function test_all_capabilities_disabled(mutable t: &testing::T) {
    must_have_debug_options_support(t)
    if godebug::new("#cpu.all").value() != "off" {
        t.skipf("skipping test: GODEBUG=cpu.all=off not set")
    }
    for (_, o) in options {
        let want = false
        {
            let got = *o.feature
            if got != want {
                t.errorf("%v: expected %v, got %v", o.name, want, got)
            }
        }
    }
}
