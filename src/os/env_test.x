// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/os/env_test.go
module os_test

import os as .
import slices
import strings
import testing
import unsafe as _

//go:linkname test_getenv os.testGetenv
// test_getenv gives us a controlled set of variables for testing Expand.
function test_getenv(s: string) -> string {
    when s is {
        "*" => {
            return "all the args"
        }
        "#" => {
            return "NARGS"
        }
        "$" => {
            return "PID"
        }
        "1" => {
            return "ARGUMENT1"
        }
        "HOME" => {
            return "/usr/gopher"
        }
        "H" => {
            return "(Value of H)"
        }
        "home_1" => {
            return "/usr/foo"
        }
        "_" => {
            return "underscore"
        }
    }
    return ""
}

//go:linkname expand_tests os.expandTests
let expand_tests: [struct { in: string, out: string }] = [
    struct { in: string, out: string } { in: "", out: "" },
    struct { in: string, out: string } { in: "$*", out: "all the args" },
    struct { in: string, out: string } { in: "$$", out: "PID" },
    struct { in: string, out: string } { in: "${*}", out: "all the args" },
    struct { in: string, out: string } { in: "$1", out: "ARGUMENT1" },
    struct { in: string, out: string } { in: "${1}", out: "ARGUMENT1" },
    struct { in: string, out: string } { in: "now is the time", out: "now is the time" },
    struct { in: string, out: string } { in: "$HOME", out: "/usr/gopher" },
    struct { in: string, out: string } { in: "$home_1", out: "/usr/foo" },
    struct { in: string, out: string } { in: "${HOME}", out: "/usr/gopher" },
    struct { in: string, out: string } { in: "${H}OME", out: "(Value of H)OME" },
    struct { in: string, out: string } { in: "A$$$#$1$H$home_1*B", out: "APIDNARGSARGUMENT1(Value of H)/usr/foo*B" },
    struct { in: string, out: string } { in: "start$+middle$^end$", out: "start$+middle$^end$" },
    struct { in: string, out: string } { in: "mixed$|bag$$$", out: "mixed$|bagPID$" },
    struct { in: string, out: string } { in: "$", out: "$" },
    struct { in: string, out: string } { in: "$}", out: "$}" },
    struct { in: string, out: string } { in: "${", out: "" },
    struct { in: string, out: string } { in: "${}", out: "" }
]

//go:linkname test_expand os.TestExpand
export function test_expand(mutable t: &testing::T) {
    for test in expand_tests {
        let result = expand(test.in, test_getenv)
        if result != test.out {
            t.errorf("Expand(%q)=%q; expected %q", test.in, result, test.out)
        }
    }
}

let mutable global: any

//go:linkname benchmark_expand os.BenchmarkExpand
export function benchmark_expand(mutable b: &testing::B) {
    b.run("noop", function(mutable b: &testing::B) {
        let mutable s: string = ""
        b.report_allocs()
        {
            let mutable i = 0
            while i < b.n {
                s = expand("tick tick tick tick", function(_: string) -> string {
                    return ""
                })
                i += 1
            }
        }
        global = s
    })
    b.run("multiple", function(mutable b: &testing::B) {
        let mutable s: string = ""
        b.report_allocs()
        {
            let mutable i = 0
            while i < b.n {
                s = expand("$a $a $a $a", function(_: string) -> string {
                    return "boom"
                })
                i += 1
            }
        }
        global = s
    })
}

//go:linkname test_consistent_environ os.TestConsistentEnviron
export function test_consistent_environ(mutable t: &testing::T) {
    let e0 = environ()
    {
        let mutable i = 0
        while i < 10 {
            let e1 = environ()
            if not slices::equal(e0, e1) {
                t.fatalf("environment changed")
            }
            i += 1
        }
    }
}

//go:linkname test_unsetenv os.TestUnsetenv
export function test_unsetenv(mutable t: &testing::T) {
    const TEST_KEY = "GO_TEST_UNSETENV"
    let set = function() -> boolean {
        let prefix = TEST_KEY + "="
        for key in environ() {
            if strings::has_prefix(key, prefix) {
                return true
            }
        }
        return false
    }
    {
        let err = setenv(TEST_KEY, "1")
        if err != nil {
            t.fatalf("Setenv: %v", err)
        }
    }
    if not set() {
        t.error("Setenv didn't set TestUnsetenv")
    }
    {
        let err = unsetenv(TEST_KEY)
        if err != nil {
            t.fatalf("Unsetenv: %v", err)
        }
    }
    if set() {
        t.fatal("Unsetenv didn't clear TestUnsetenv")
    }
}

//go:linkname test_clearenv os.TestClearenv
export function test_clearenv(mutable t: &testing::T) {
    const TEST_KEY = "GO_TEST_CLEARENV"
    const TEST_VALUE = "1"
    defer function(orig_env: [string]) {
        for pair in orig_env {
            let i = strings::index(pair[1..], "=") + 1
            {
                let err = setenv(pair[..<i], pair[i + 1..])
                if err != nil {
                    t.errorf("Setenv(%q, %q) failed during reset: %v", pair[..<i], pair[i + 1..], err)
                }
            }
        }
    }(environ())
    {
        let err = setenv(TEST_KEY, TEST_VALUE)
        if err != nil {
            t.fatalf("Setenv(%q, %q) failed: %v", TEST_KEY, TEST_VALUE, err)
        }
    }
    {
        let (_, ok) = lookup_env(TEST_KEY)
        if not ok {
            t.errorf("Setenv(%q, %q) didn't set $%s", TEST_KEY, TEST_VALUE, TEST_KEY)
        }
    }
    clearenv()
    {
        let (val, ok) = lookup_env(TEST_KEY)
        if ok {
            t.errorf("Clearenv() didn't clear $%s, remained with value %q", TEST_KEY, val)
        }
    }
}

//go:linkname test_lookup_env os.TestLookupEnv
export function test_lookup_env(mutable t: &testing::T) {
    const SMALLPOX = "SMALLPOX"
    let (value, mutable ok) = lookup_env(SMALLPOX)
    if ok or value != "" {
        t.fatalf("%s=%q", SMALLPOX, value)
    }
    defer unsetenv(SMALLPOX)
    let err = setenv(SMALLPOX, "virus")
    if err != nil {
        t.fatalf("failed to release smallpox virus")
    }
    (_, ok) = lookup_env(SMALLPOX)
    if not ok {
        t.errorf("smallpox release failed; world remains safe but LookupEnv is broken")
    }
}

//go:linkname test_environ_consistency os.TestEnvironConsistency
// On Windows, Environ was observed to report keys with a single leading "=".
// Check that they are properly reported by LookupEnv and can be set by SetEnv.
// See https://golang.org/issue/49886.
export function test_environ_consistency(mutable t: &testing::T) {
    t.parallel()
    for kv in environ() {
        let mutable i = strings::index(kv, "=")
        if i == 0 {
            i = strings::index(kv[1..], "=") + 1
        }
        if i < 0 {
            t.errorf("Environ entry missing '=': %q", kv)
        }
        let k = kv[..<i]
        let v = kv[i + 1..]
        let (v2, ok) = lookup_env(k)
        if not ok or v != v2 {
            t.errorf("Environ contains %q, but LookupEnv(%q) = %q, %t", kv, k, v2, ok)
        }
        {
            let err = setenv(k, v)
            if err != nil {
                t.errorf("Environ contains %q, but SetEnv(%q, %q) = %q", kv, k, v, err)
            }
        }
    }
}
