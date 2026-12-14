// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix

// Translated from go1.27.5 src/os/env_unix_test.go
module os_test

import fmt
import os as .
import testing
import unsafe as _

//go:linkname setenv_einval_tests os.setenvEinvalTests
let setenv_einval_tests: [struct { k: string, v: string }] = [struct { k: string, v: string } { k: "", v: "" }, struct { k: string, v: string } { k: "k=v", v: "" }, struct { k: string, v: string } { k: "\x00", v: "" }, struct { k: string, v: string } { k: "k", v: "\x00" }]

//go:linkname test_setenv_unix_einval os.TestSetenvUnixEinval
export function test_setenv_unix_einval(mutable t: &testing::T) {
    for tt in setenv_einval_tests {
        let err = setenv(tt.k, tt.v)
        if err == nil {
            t.errorf("Setenv(%q, %q) == nil, want error", tt.k, tt.v)
        }
    }
}

//go:linkname shell_special_var_tests os.shellSpecialVarTests
let shell_special_var_tests: [struct { k: string, v: string }] = [
    struct { k: string, v: string } { k: "*", v: "asterisk" },
    struct { k: string, v: string } { k: "#", v: "pound" },
    struct { k: string, v: string } { k: "$", v: "dollar" },
    struct { k: string, v: string } { k: "@", v: "at" },
    struct { k: string, v: string } { k: "!", v: "exclamation mark" },
    struct { k: string, v: string } { k: "?", v: "question mark" },
    struct { k: string, v: string } { k: "-", v: "dash" }
]

//go:linkname test_expand_env_shell_special_var os.TestExpandEnvShellSpecialVar
export function test_expand_env_shell_special_var(mutable t: &testing::T) {
    for tt in shell_special_var_tests {
        setenv(tt.k, tt.v)
        defer unsetenv(tt.k)
        let arg_raw = fmt::sprintf("$%s", tt.k)
        let arg_with_brace = fmt::sprintf("${%s}", tt.k)
        {
            let got_raw = expand_env(arg_raw)
            let got_brace = expand_env(arg_with_brace)
            if got_raw != got_brace {
                t.errorf("ExpandEnv(%q) = %q, ExpandEnv(%q) = %q; expect them to be equal", arg_raw, got_raw, arg_with_brace, got_brace)
            }
        }
    }
}
