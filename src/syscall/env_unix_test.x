// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix || (js && wasm) || plan9 || wasip1

// Translated from go1.27.5 src/syscall/env_unix_test.go
module syscall_test

import fmt
import strconv
import strings
import syscall
import testing
import unsafe as _

struct Env {
    name: string,
    val: string,
}

//go:linkname gen_dummy_env syscall.genDummyEnv
function gen_dummy_env(tb: testing::TB, size: integer) -> [Env] {
    tb.helper()
    let mutable env_list = ([Env])::with_length(size)
    for idx in 0..<size {
        env_list[idx] = Env { name: fmt::sprintf("DUMMY_VAR_%d", idx), val: fmt::sprintf("val-%d", idx * 100) }
    }
    return env_list
}

//go:linkname set_dummy_env syscall.setDummyEnv
function set_dummy_env(tb: testing::TB, env_list: [Env]) {
    tb.helper()
    for env in env_list {
        {
            let err = syscall::setenv(env.name, env.val)
            if err != nil {
                tb.fatalf("setenv %s=%q failed: %v", env.name, env.val, err)
            }
        }
    }
}

//go:linkname setup_env_cleanup syscall.setupEnvCleanup
function setup_env_cleanup(tb: testing::TB) {
    tb.helper()
    let mutable original_env = ({string: string})::new()
    for env in syscall::environ() {
        let fields = strings::split_n(env, "=", 2)
        let name = fields[0]
        let val = fields[1]
        original_env[name] = val
    }
    tb.cleanup(function() {
        syscall::clearenv()
        for (name, val) in original_env {
            {
                let err = syscall::setenv(name, val)
                if err != nil {
                    tb.fatalf("could not reset env %s=%q: %v", name, val, err)
                }
            }
        }
    })
}

//go:linkname test_clearenv syscall.TestClearenv
export function test_clearenv(mutable t: &testing::T) {
    setup_env_cleanup(t)
    t.run("DummyVars-4096", function(mutable t: &testing::T) {
        let env_list = gen_dummy_env(t, 4096)
        set_dummy_env(t, env_list)
        {
            let env = syscall::environ()
            if env.length() < 4096 {
                t.fatalf("env is missing dummy variables: %v", env)
            }
        }
        for idx in 0..<4096 {
            let name = fmt::sprintf("DUMMY_VAR_%d", idx)
            {
                let (_, ok) = syscall::getenv(name)
                if not ok {
                    t.fatalf("env is missing dummy variable %s", name)
                }
            }
        }
        syscall::clearenv()
        {
            let env = syscall::environ()
            if env.length() != 0 {
                t.fatalf("clearenv should've cleared all variables: %v still set", env)
            }
        }
        for idx in 0..<4096 {
            let name = fmt::sprintf("DUMMY_VAR_%d", idx)
            {
                let (val, ok) = syscall::getenv(name)
                if ok {
                    t.fatalf("clearenv should've cleared all variables: %s=%q still set", name, val)
                }
            }
        }
    })
    t.run("GODEBUG", function(mutable t: &testing::T) {
        let env_list = gen_dummy_env(t, 100)
        set_dummy_env(t, env_list)
        let do_nil_panic = function() -> any {
            let mutable ret: any = nil
            defer function() {
                ret = recover()
            }()
            panic(nil)
        }
        {
            let err = syscall::setenv("GODEBUG", "panicnil=1")
            if err != nil {
                t.fatalf("setenv GODEBUG=panicnil=1 failed: %v", err)
            }
        }
        let mutable got = do_nil_panic()
        if got != nil {
            t.fatalf("GODEBUG=panicnil=1 did not allow for nil panic: got %#v", got)
        }
        syscall::clearenv()
        {
            let env = syscall::environ()
            if env.length() != 0 {
                t.fatalf("clearenv should've cleared all variables: %v still set", env)
            }
        }
        got = do_nil_panic()
        if got == nil {
            t.fatalf("GODEBUG=panicnil=1 being unset didn't reset panicnil behaviour")
        }
        {
            let (godebug, ok) = syscall::getenv("GODEBUG")
            if ok {
                t.fatalf("GODEBUG still exists in environment despite being unset: GODEBUG=%q", godebug)
            }
        }
    })
}

//go:linkname benchmark_clearenv syscall.BenchmarkClearenv
export function benchmark_clearenv(mutable b: &testing::B) {
    setup_env_cleanup(b)
    b.reset_timer()
    for size in [100, 1000, 10000] {
        b.run(strconv::itoa(size), function(mutable b: &testing::B) {
            let env_list = gen_dummy_env(b, size)
            while b.loop() {
                set_dummy_env(b, env_list)
                syscall::clearenv()
            }
        })
    }
}
