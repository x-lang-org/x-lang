// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/scriptcmds_test.go
module main_test

import cmd.go.internal.work
import cmd.internal.script
import cmd.internal.script.scripttest
import errors
import fmt
import os
import os.exec
import strings
import sync
import time

function script_commands(interrupt: os::Signal, wait_delay: time::Duration) -> {string: script::Cmd} {
    let mutable cmds = scripttest::default_cmds()
    let mutable cancel: (&exec::Cmd) -> Error = nil
    if interrupt != nil {
        cancel = function(mutable cmd: &exec::Cmd) -> Error {
            return cmd.process.signal(interrupt)
        }
    }
    let cmd_exec = script::exec(cancel, wait_delay)
    cmds["exec"] = cmd_exec
    let add = function(name: string, cmd: script::Cmd) {
        {
            let (_, ok) = cmds[name]
            if ok {
                panic(fmt::sprintf("command %q is already registered", name))
            }
        }
        cmds[name] = cmd
    }
    add("cc", script_cc(cmd_exec))
    let cmd_go = script_go(cancel, wait_delay)
    add("go", cmd_go)
    add("stale", script_stale(cmd_go))
    return cmds
}

// script_cc runs the C compiler along with platform specific options.
function script_cc(cmd_exec: script::Cmd) -> script::Cmd {
    return script::command(script::CmdUsage { summary: "run the platform C compiler", args: "args..." }, function(mutable s: &script::State, args: [string]...) -> (script::WaitFunc, Error) {
        let fake_vendor_dir_provider = function() -> string {
            return ""
        }
        let mutable b = work::new_builder(s.getwd(), fake_vendor_dir_provider)
        let (wait, err) = cmd_exec.run(s, b.gcc_cmd(".", "").extend(args)...)
        if err != nil {
            return (wait, err)
        }
        let wait_and_clean = function(s: &script::State) -> (string, string, Error) {
            let mutable stdout: string = ""
            let mutable stderr: string = ""
            let mutable err: Error = nil
            (stdout, stderr, err) = wait(s)
            {
                let close_err = b.close()
                if err == nil {
                    err = close_err
                }
            }
            return (stdout, stderr, err)
        }
        return (wait_and_clean, nil)
    })
}

let mutable script_go_invoked = sync::Map {}

// script_go runs the go command.
function script_go(cancel: (&exec::Cmd) -> Error, wait_delay: time::Duration) -> script::Cmd {
    let cmd = script::program(test_go, cancel, wait_delay)
    return script::command(*cmd.usage(), function(mutable state: &script::State, s: [string]...) -> (script::WaitFunc, Error) {
        let (t, ok) = tb_from_context(state.context())
        if not ok {
            return (nil, errors::new("script Context unexpectedly missing testing.TB key"))
        }
        let (_, dup) = script_go_invoked.load_or_store(t, true)
        if not dup {
            t.cleanup(function() {
                script_go_invoked.delete(t)
            })
        }
        return cmd.run(state, s...)
    })
}

// script_stale checks that the named build targets are stale.
function script_stale(cmd_go: script::Cmd) -> script::Cmd {
    return script::command(script::CmdUsage { summary: "check that build targets are stale", args: "target..." }, function(mutable s: &script::State, args: [string]...) -> (script::WaitFunc, Error) {
        if args.length() == 0 {
            return (nil, script::err_usage)
        }
        let tmpl = "{{if .Error}}{{.ImportPath}}: {{.Error.Err}}" + "{{else}}{{if not .Stale}}{{.ImportPath}} ({{.Target}}) is not stale{{end}}" + "{{end}}"
        let (wait, mutable err) = cmd_go.run(s, ["list", "-e", "-f=" + tmpl].extend(args)...)
        if err != nil {
            return (nil, err)
        }
        let mutable stdout: string = ""
        let mutable stderr: string = ""
        (stdout, stderr, err) = wait(s)
        if stderr.length() != 0 {
            s.logf("%s", stderr)
        }
        if err != nil {
            return (nil, err)
        }
        {
            let out = strings::trim_space(stdout)
            if out != "" {
                return (nil, errors::new(out))
            }
        }
        return (nil, nil)
    })
}
