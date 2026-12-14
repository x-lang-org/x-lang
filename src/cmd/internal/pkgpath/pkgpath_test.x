// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/internal/pkgpath/pkgpath_test.go
module pkgpath

import internal.testenv
import os
import testing

const TEST_ENV_NAME = "GO_PKGPATH_TEST_COMPILER"

// This init function supports TestToSymbolFunc. For simplicity,
// we use the test binary itself as a sample gccgo driver.
// We set an environment variable to specify how it should behave.
function init() {
    when os::getenv(TEST_ENV_NAME) is {
        "" => {
            return
        }
        "v1" => {
            os::stdout.write_string(".string\t\"go.l__ufer.Run\"")
            os::exit(0)
        }
        "v2" => {
            os::stdout.write_string(".string\t\"go.l..u00e4ufer.Run\"")
            os::exit(0)
        }
        "v3" => {
            os::stdout.write_string(".string\t\"go_0l_u00e4ufer.Run\"")
            os::exit(0)
        }
        "error" => {
            os::stdout.write_string("unknown string")
            os::exit(0)
        }
    }
}

export function test_to_symbol_func(mutable t: &testing::T) {
    testenv::must_have_exec(t)
    const INPUT = "pä世🜃"
    let tests: [struct { env: string, fail: boolean, mangled: string }] = [struct { env: string, fail: boolean, mangled: string } { env: "v1", mangled: "p___" }, struct { env: string, fail: boolean, mangled: string } { env: "v2", mangled: "p..u00e4..u4e16..U0001f703" }, struct { env: string, fail: boolean, mangled: string } { env: "v3", mangled: "p_u00e4_u4e16_U0001f703" }, struct { env: string, fail: boolean, mangled: string } { env: "error", fail: true }]
    let cmd = os::args[0]
    let tmpdir = t.common.temp_dir()
    defer os::unsetenv(TEST_ENV_NAME)
    for test in tests {
        t.run(test.env, function(mutable t: &testing::T) {
            os::setenv(TEST_ENV_NAME, test.env)
            let (fn, err) = to_symbol_func(cmd, tmpdir)
            if err != nil {
                if not test.fail {
                    t.common.errorf("ToSymbolFunc(%q, %q): unexpected error %v", cmd, tmpdir, err)
                }
            } else if test.fail {
                t.common.errorf("ToSymbolFunc(%q, %q) succeeded but expected to fail", cmd, tmpdir)
            } else {
                {
                    let got = fn(INPUT)
                    let want = test.mangled
                    if got != want {
                        t.common.errorf("ToSymbolFunc(%q, %q)(%q) = %q, want %q", cmd, tmpdir, INPUT, got, want)
                    }
                }
            }
        })
    }
}

let symbol_tests: [struct { input: string, v1: string, v2: string, v3: string }] = [struct { input: string, v1: string, v2: string, v3: string } { input: "", v1: "", v2: "", v3: "" }, struct { input: string, v1: string, v2: string, v3: string } { input: "bytes", v1: "bytes", v2: "bytes", v3: "bytes" }, struct { input: string, v1: string, v2: string, v3: string } {
    input: "net/http",
    v1: "net_http",
    v2: "net..z2fhttp",
    v3: "net_1http",
}, struct { input: string, v1: string, v2: string, v3: string } {
    input: "golang.org/x/net/http",
    v1: "golang_org_x_net_http",
    v2: "golang.x2eorg..z2fx..z2fnet..z2fhttp",
    v3: "golang_0org_1x_1net_1http",
}, struct { input: string, v1: string, v2: string, v3: string } {
    input: "pä世.🜃",
    v1: "p____",
    v2: "p..u00e4..u4e16.x2e..U0001f703",
    v3: "p_u00e4_u4e16_0_U0001f703",
}]

export function test_v1(mutable t: &testing::T) {
    for test in symbol_tests {
        {
            let got = to_symbol_v1(test.input)
            let want = test.v1
            if got != want {
                t.common.errorf("toSymbolV1(%q) = %q, want %q", test.input, got, want)
            }
        }
    }
}

export function test_v2(mutable t: &testing::T) {
    for test in symbol_tests {
        {
            let got = to_symbol_v2(test.input)
            let want = test.v2
            if got != want {
                t.common.errorf("toSymbolV2(%q) = %q, want %q", test.input, got, want)
            }
        }
    }
}

export function test_v3(mutable t: &testing::T) {
    for test in symbol_tests {
        {
            let got = to_symbol_v3(test.input)
            let want = test.v3
            if got != want {
                t.common.errorf("toSymbolV3(%q) = %q, want %q", test.input, got, want)
            }
        }
    }
}
