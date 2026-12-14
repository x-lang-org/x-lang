// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/testenv/exec.go
module testenv

import context
import errors
import fmt
import os
import os.exec
import runtime
import strconv
import strings
import sync
import testing
import time

// must_have_exec checks that the current system can start new processes
// using os.StartProcess or (more commonly) exec.Command.
// If not, MustHaveExec calls t.Skip with an explanation.
// On some platforms MustHaveExec checks for exec support by re-executing the
// current executable, which must be a binary built by 'go test'.
// We intentionally do not provide a HasExec function because of the risk of
// inappropriate recursion in TestMain functions.
// To check for exec support outside of a test, just try to exec the command.
// If exec is not supported, testenv.SyscallIsNotSupported will return true
// for the resulting error.
export function must_have_exec(t: testing::TB) {
    {
        let err = try_exec()
        if err != nil {
            let msg = fmt::sprintf("cannot exec subprocess on %s/%s: %v", runtime::GOOS, runtime::GOARCH, err)
            if t == nil {
                panic(msg)
            }
            t.helper()
            t.skip("skipping test:", msg)
        }
    }
}

let try_exec = sync::once_value(function() -> Error {
    when runtime::GOOS is {
        "wasip1" | "js" | "ios" => {
        }
        _ => {
            return nil
        }
    }
    if not testing::testing() {
        return errors::new("can't probe for exec support with a non-test executable")
    }
    let (exe, err) = exe_path()
    if err != nil {
        return fmt::errorf("can't probe for exec support: %w", err)
    }
    let mutable cmd = exec::command(exe, "-test.list=^$")
    cmd.env = orig_env
    return cmd.run()
})

// executable is a wrapper around `must_have_exec` and `os::executable`.
// It returns the path name for the executable that started the current process,
// or skips the test if the current system can't start new processes,
// or fails the test if the path can not be obtained.
export function executable(t: testing::TB) -> string {
    must_have_exec(t)
    let (exe, err) = exe_path()
    if err != nil {
        let msg = fmt::sprintf("os.Executable error: %v", err)
        if t == nil {
            panic(msg)
        }
        t.fatal(msg)
    }
    return exe
}

let exe_path = sync::once_values(function() -> (string, Error) {
    return os::executable()
})

let mutable exec_paths: sync::Map

// must_have_exec_path checks that the current system can start the named executable
// using os.StartProcess or (more commonly) exec.Command.
// If not, MustHaveExecPath calls t.Skip with an explanation.
export function must_have_exec_path(t: testing::TB, path: string) {
    must_have_exec(t)
    let (mutable err, found) = exec_paths.load(path)
    if not found {
        (_, err) = exec::look_path(path)
        (err, _) = exec_paths.load_or_store(path, err)
    }
    if err != nil {
        t.helper()
        t.skipf("skipping test: %s: %s", path, err)
    }
}

// clean_cmd_env will fill cmd.Env with the environment, excluding certain
// variables that could modify the behavior of the Go tools such as
// GODEBUG and GOTRACEBACK.
// If the caller wants to set cmd.Dir, set it before calling this function,
// so PWD will be set correctly in the environment.
export function clean_cmd_env(mutable cmd: &exec::Cmd) -> &exec::Cmd {
    if cmd.env != nil {
        panic("environment already set")
    }
    for env in cmd.environ() {
        if strings::has_prefix(env, "GODEBUG=") {
            continue
        }
        if strings::has_prefix(env, "GOTRACEBACK=") {
            continue
        }
        cmd.env = cmd.env.appending(env)
    }
    return cmd
}

// command_context is like exec.CommandContext, but:
// - skips t if the platform does not support os/exec,
// - sends SIGQUIT (if supported by the platform) instead of SIGKILL
// in its Cancel function
// - if the test has a deadline, adds a Context timeout and WaitDelay
// for an arbitrary grace period before the test's deadline expires,
// - fails the test if the command does not complete before the test's deadline, and
// - sets a Cleanup function that verifies that the test did not leak a subprocess.
export function command_context(t: testing::TB, mutable ctx: context::Context, name: string, args: [string]...) -> &exec::Cmd {
    t.helper()
    must_have_exec(t)
    let mutable cancel_ctx: context::CancelFunc = nil
    let mutable grace_period: time::Duration = 0
    {
        let (t, ok) = try_as<interface { testing::TB; function deadline() -> (time::Time, boolean) }>(t)
        if ok {
            {
                let (td, ok) = t.deadline()
                if ok {
                    grace_period = 100 * time::MILLISECOND
                    {
                        let s = os::getenv("GO_TEST_TIMEOUT_SCALE")
                        if s != "" {
                            let (scale, err) = strconv::atoi(s)
                            if err != nil {
                                t.fatalf("invalid GO_TEST_TIMEOUT_SCALE: %v", err)
                            }
                            grace_period *= scale as time::Duration
                        }
                    }
                    let test_timeout = time::until(td)
                    {
                        let gp = test_timeout / 20
                        if gp > grace_period {
                            grace_period = gp
                        }
                    }
                    let cmd_timeout = test_timeout - 2 * grace_period
                    {
                        let (cd, ok) = ctx.deadline()
                        if not ok or time::until(cd) > cmd_timeout {
                            (ctx, cancel_ctx) = context::with_timeout(ctx, cmd_timeout)
                        }
                    }
                }
            }
        }
    }
    let mutable cmd = exec::command_context(ctx, name, args...)
    cmd.cancel = function() -> Error {
        if cancel_ctx != nil and ctx.err() == context::deadline_exceeded {
            t.errorf("test timed out while running command: %v", cmd)
        } else {
            t.logf("%v: terminating command: %v", ctx.err(), cmd)
        }
        return cmd.process.signal(sigquit)
    }
    cmd.wait_delay = grace_period
    t.cleanup(function() {
        if cancel_ctx != nil {
            cancel_ctx()
        }
        if cmd.process != nil and cmd.process_state == nil {
            t.errorf("command was started, but test did not wait for it to complete: %v", cmd)
        }
    })
    return cmd
}

// command is like exec.Command, but applies the same changes as
// testenv.CommandContext (with a default Context).
export function command(t: testing::TB, name: string, args: [string]...) -> &exec::Cmd {
    t.helper()
    return command_context(t, context::background(), name, args...)
}
