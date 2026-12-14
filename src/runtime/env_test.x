// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/env_test.go
module runtime_test

import runtime
import syscall
import testing

export function test_fixed_goroot(mutable t: &testing::T) {
    {
        let (orig, ok) = syscall::getenv("GOROOT")
        if ok {
            defer syscall::setenv("GOROOT", orig)
        } else {
            defer syscall::unsetenv("GOROOT")
        }
    }
    let envs = runtime::envs()
    let oldenvs = ([string])::with_length(0).extend(envs)
    defer runtime::set_envs(oldenvs)
    let want = runtime::goroot()
    runtime::set_envs(envs[..<0].appending("GOROOT=" + want))
    {
        let got = runtime::goroot()
        if got != want {
            t.common.errorf("initial runtime.GOROOT()=%q, want %q", got, want)
        }
    }
    {
        let err = syscall::setenv("GOROOT", "/os")
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let got = runtime::goroot()
        if got != want {
            t.common.errorf("after setenv runtime.GOROOT()=%q, want %q", got, want)
        }
    }
    {
        let err = syscall::unsetenv("GOROOT")
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let got = runtime::goroot()
        if got != want {
            t.common.errorf("after unsetenv runtime.GOROOT()=%q, want %q", got, want)
        }
    }
}
