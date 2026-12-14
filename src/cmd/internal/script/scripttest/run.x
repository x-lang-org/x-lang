// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package scripttest adapts the script engine for use in tests.

// Translated from go1.27.5 src/cmd/internal/script/scripttest/run.go
module scripttest

import bytes
import cmd.internal.script
import context
import fmt
import internal.testenv
import internal.txtar
import io.fs
import os
import os.exec
import path.filepath
import runtime
import strings
import testing
import time

// ToolReplacement records the name of a tool to replace
// within a given GOROOT for script testing purposes.
export struct ToolReplacement {
    export tool_name: string,
    export replacement_path: string,
    export env_var: string,
}

// new_engine constructs a new `script::Engine` and environment to be used with
// `run_tests`.
export function new_engine(mutable t: &testing::T, repls: [ToolReplacement]) -> (&script::Engine, [string]) {
    testenv::must_have_go_build(t)
    if runtime::GOOS == "plan9" {
        t.common.skipf("no symlinks on plan9")
    }
    let (gotool, err) = testenv::go_tool()
    if err != nil {
        t.common.fatalf("locating go tool: %v", err)
    }
    let go_env = function(name: string) -> string {
        let (out, err) = exec::command(gotool, "env", name).combined_output()
        if err != nil {
            t.common.fatalf("go env %s: %v\n%s", name, err, out)
        }
        return strings::trim_space(out as string)
    }
    let mutable cmds = default_cmds()
    let conds = default_conds()
    let addcmd = function(name: string, cmd: script::Cmd) {
        {
            let (_, ok) = cmds[name]
            if ok {
                panic(fmt::sprintf("command %q is already registered", name))
            }
        }
        cmds[name] = cmd
    }
    let prepend_to_path = function(mutable env: [string], dir: string) {
        let mutable found = false
        for k in 0..<env.length() {
            let ev = env[k]
            if not strings::has_prefix(ev, "PATH=") {
                continue
            }
            let oldpath = ev[5..]
            env[k] = "PATH=" + dir + (filepath::LIST_SEPARATOR as string) + oldpath
            found = true
            break
        }
        if not found {
            t.common.fatalf("could not update PATH")
        }
    }
    let setenv = function(mutable env: [string], varname: string, val: string) -> [string] {
        let pref = varname + "="
        let mutable found = false
        for k in 0..<env.length() {
            if not strings::has_prefix(env[k], pref) {
                continue
            }
            env[k] = pref + val
            found = true
            break
        }
        if not found {
            env = env.appending(varname + "=" + val)
        }
        return env
    }
    let interrupt = function(mutable cmd: &exec::Cmd) -> Error {
        return cmd.process.signal(os::interrupt)
    }
    let grace_period = subprocess_grace_period(t.deadline())
    let cmd_exec = script::exec(interrupt, grace_period)
    cmds["exec"] = cmd_exec
    let goroot = go_env("GOROOT")
    let tmpdir = t.common.temp_dir()
    let tgr = setup_test_go_root(t, tmpdir, goroot)
    for repl in repls {
        replace_go_tool_in_test_go_root(t, tgr, repl.tool_name, repl.replacement_path)
    }
    let testgo = filepath::join(tgr, "bin", "go")
    let gocmd = script::program(testgo, interrupt, grace_period)
    addcmd("go", gocmd)
    addcmd("cc", script_cc(cmd_exec, go_env("CC")))
    let go_host_os = go_env("GOHOSTOS")
    let go_host_arch = go_env("GOHOSTARCH")
    add_tool_chain_script_conditions(t, conds, go_host_os, go_host_arch)
    let mutable env = os::environ()
    prepend_to_path(env, filepath::join(tgr, "bin"))
    env = setenv(env, "GOROOT", tgr)
    env = setenv(env, "GOOS", runtime::GOOS)
    env = setenv(env, "GOARCH", runtime::GOARCH)
    for repl in repls {
        let chunks = strings::split(repl.env_var, "=")
        if chunks.length() != 2 {
            t.common.fatalf("malformed env var setting: %s", repl.env_var)
        }
        env = env.appending(repl.env_var)
    }
    let engine = &script::Engine { conds: conds, cmds: cmds, quiet: not testing::verbose() }
    return (engine, env)
}

// run_tool_script_test kicks off a set of script tests runs for
// a tool of some sort (compiler, linker, etc). The expectation
// is that we'll be called from the top level cmd/X dir for tool X,
// and that instead of executing the install tool X we'll use the
// test binary instead.
export function run_tool_script_test(mutable t: &testing::T, repls: [ToolReplacement], scriptsdir: string, fix_readme: boolean) {
    let (gotool, err) = testenv::go_tool()
    if err != nil {
        t.common.fatalf("locating go tool: %v", err)
    }
    let (engine, env) = new_engine(t, repls)
    t.run("README", function(t: &testing::T) {
        check_script_readme(t, engine, env, scriptsdir, gotool, fix_readme)
    })
    let ctx = context::background()
    let pattern = filepath::join(scriptsdir, "*.txt")
    run_tests(t, ctx, engine, env, pattern)
}

// script_test_context returns a context with a grace period for cleaning up
// subprocesses of a script test.
// When we run commands that execute subprocesses, we want to reserve two grace
// periods to clean up. We will send the first termination signal when the
// context expires, then wait one grace period for the process to produce
// whatever useful output it can (such as a stack trace). After the first grace
// period expires, we'll escalate to os.Kill, leaving the second grace period
// for the test function to record its output before the test process itself
// terminates.
// The grace period is 100ms or 5% of the time remaining until
// [testing.T.Deadline], whichever is greater.
export function script_test_context(mutable t: &testing::T, mutable ctx: context::Context) -> context::Context {
    let (deadline, ok) = t.deadline()
    if not ok {
        return ctx
    }
    let grace_period = subprocess_grace_period(deadline, ok)
    let mutable timeout = time::until(deadline)
    timeout -= 2 * grace_period
    let mutable cancel: context::CancelFunc = nil
    (ctx, cancel) = context::with_timeout(ctx, timeout)
    t.common.cleanup(cancel)
    return ctx
}

// subprocess_grace_period returns a grace period for terminating subprocesses
// created by the commands of a script test.
function subprocess_grace_period(deadline: time::Time, has_deadline: boolean) -> time::Duration {
    let grace_period = 100 * time::MILLISECOND
    if not has_deadline {
        return grace_period
    }
    let timeout = time::until(deadline)
    return max(grace_period, timeout / 20)
}

// run_tests kicks off one or more script-based tests using the
// specified engine, running all test files that match pattern.
// This function adapted from Russ's rsc.io/script/scripttest#Run
// function, which was in turn forked off cmd/go's runner.
export function run_tests(mutable t: &testing::T, mutable ctx: context::Context, engine: &script::Engine, env: [string], pattern: string) {
    ctx = script_test_context(t, ctx)
    let (files, _) = filepath::glob(pattern)
    if files.length() == 0 {
        t.common.fatal("no testdata")
    }
    for file in files {
        let file = file
        let name = strings::trim_suffix(filepath::base(file), ".txt")
        t.run(name, function(mutable t: &testing::T) {
            t.parallel()
            let workdir = t.common.temp_dir()
            let (mutable s, mutable err) = script::new_state(ctx, workdir, env)
            if err != nil {
                t.common.fatal(err)
            }
            defer fix_permissions(t, workdir)
            let mutable a: &txtar::Archive = nil
            (a, err) = txtar::parse_file(file)
            if err != nil {
                t.common.fatal(err)
            }
            init_script_dirs(t, s)
            {
                let err = s.extract_files(a)
                if err != nil {
                    t.common.fatal(err)
                }
            }
            t.common.log(time::now().utc().format(time::RFC3339))
            let (work, _) = s.lookup_env("WORK")
            t.common.logf("$WORK=%s", work)
            run(t, engine, s, file, bytes::new_reader(a.comment))
        })
    }
}

function fix_permissions(mutable t: &testing::T, dir: string) {
    t.common.helper()
    filepath::walk_dir(dir, function(path: string, info: fs::DirEntry, err: Error) -> Error {
        if err != nil or info.is_dir() {
            os::chmod(path, 0o777)
        }
        return nil
    })
}

// init_script_dirs sets up directories for executing a script test.
// - WORK (env var) is set to the current working directory.
// - TMPDIR (env var; TMP on Windows) is set to $WORK/tmp.
// - $TMPDIR is created.
export function init_script_dirs(t: testing::TB, mutable s: &script::State) {
    let must = function(err: Error) {
        if err != nil {
            t.helper()
            t.fatal(err)
        }
    }
    let work = s.getwd()
    must(s.setenv("WORK", work))
    must(os::mkdir_all(filepath::join(work, "tmp"), 0o777))
    must(s.setenv(temp_env_name(), filepath::join(work, "tmp")))
}

function temp_env_name() -> string {
    when runtime::GOOS is {
        "windows" => {
            return "TMP"
        }
        "plan9" => {
            return "TMPDIR"
        }
        _ => {
            return "TMPDIR"
        }
    }
}

// script_cc runs the platform C compiler.
function script_cc(cmd_exec: script::Cmd, ccexe: string) -> script::Cmd {
    return script::command(script::CmdUsage { summary: "run the platform C compiler", args: "args..." }, function(s: &script::State, args: [string]...) -> (script::WaitFunc, Error) {
        return cmd_exec.run(s, [ccexe].extend(args)...)
    })
}
