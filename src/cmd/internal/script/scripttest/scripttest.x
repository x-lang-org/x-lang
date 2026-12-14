// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package scripttest adapts the script engine for use in tests.

// Translated from go1.27.5 src/cmd/internal/script/scripttest/scripttest.go
module scripttest

import bufio
import cmd.internal.pathcache
import cmd.internal.script
import errors
import io
import strings
import testing

// default_cmds returns a set of broadly useful script commands.
// This set includes all of the commands in script.DefaultCmds,
// as well as a "skip" command that halts the script and causes the
// testing.TB passed to Run to be skipped.
export function default_cmds() -> {string: script::Cmd} {
    let mutable cmds = script::default_cmds()
    cmds["skip"] = skip()
    return cmds
}

// default_conds returns a set of broadly useful script conditions.
// This set includes all of the conditions in script.DefaultConds,
// as well as:
// - Conditions of the form "exec:foo" are active when the executable "foo" is
// found in the test process's PATH, and inactive when the executable is
// not found.
// - "short" is active when testing.Short() is true.
// - "verbose" is active when testing.Verbose() is true.
export function default_conds() -> {string: script::Cond} {
    let mutable conds = script::default_conds()
    conds["exec"] = cached_exec()
    conds["short"] = script::bool_condition("testing.Short()", testing::short())
    conds["verbose"] = script::bool_condition("testing.Verbose()", testing::verbose())
    return conds
}

// run runs the script from the given filename starting at the given initial state.
// When the script completes, Run closes the state.
export function run(t: testing::TB, mutable e: &script::Engine, mutable s: &script::State, filename: string, test_script: io::Reader) {
    t.helper()
    let err = function() -> Error {
        let mutable err: Error = nil
        let mutable log = &strings::Builder {}
        log.write_string("\n")
        t.helper()
        defer function() {
            t.helper()
            {
                let close_err = s.close_and_wait(log)
                if err == nil {
                    err = close_err
                }
            }
            if log.len() > 0 {
                t.log(strings::trim_suffix(log.string(), "\n"))
            }
        }()
        if testing::verbose() {
            let (wait, err) = script::env().run(s)
            if err != nil {
                t.fatal(err)
            }
            if wait != nil {
                let (stdout, stderr, err) = wait(s)
                if err != nil {
                    t.fatalf("env: %v\n%s", err, stderr)
                }
                if stdout.length() > 0 {
                    s.logf("%s\n", stdout)
                }
            }
        }
        return e.execute(s, filename, bufio::new_reader(test_script), log)
    }()
    {
        let (skip, ok) = errors::as_type<SkipError>(err)
        if ok {
            if skip.msg == "" {
                t.skip("SKIP")
            } else {
                t.skipf("SKIP: %v", skip.msg)
            }
        }
    }
    if err != nil {
        t.errorf("FAIL: %v", err)
    }
}

// skip returns a sentinel error that causes Run to mark the test as skipped.
export function skip() -> script::Cmd {
    return script::command(script::CmdUsage { summary: "skip the current test", args: "[msg]" }, function(_: &script::State, args: [string]...) -> (script::WaitFunc, Error) {
        if args.length() > 1 {
            return (nil, script::err_usage)
        }
        if args.length() == 0 {
            return (nil, SkipError { msg: "" })
        }
        return (nil, SkipError { msg: args[0] })
    })
}

// SkipError is returned by a script test that executes the `skip` command.
export struct SkipError {
    msg: string,
}

export function (s: SkipError).error() -> string {
    if s.msg == "" {
        return "skip"
    }
    return s.msg
}

// cached_exec returns a Condition that reports whether the PATH of the test
// binary itself (not the script's current environment) contains the named
// executable.
export function cached_exec() -> script::Cond {
    return script::cached_condition("<suffix> names an executable in the test binary's PATH", function(name: string) -> (boolean, Error) {
        let (_, err) = pathcache::look_path(name)
        return (err == nil, nil)
    })
}
