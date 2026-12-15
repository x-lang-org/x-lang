// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package base defines shared basic pieces of the go command,
// in particular logging and the Command structure.

// X 0.0.1 — src/cmd/go/internal/base/base.x
module base

import context
import flag
import fmt
import log
import os
import os.exec
import reflect
import slices
import strings
import sync
import time
import cmd.go.internal.cfg
import cmd.go.internal.str

// A Command is an implementation of a go command
// like go build or go fix.
export struct Command {
    export run: (context::Context, &Command, [string]) -> unit,
    export usage_line: string,
    export short: string,
    export long: string,
    export flag: flag::FlagSet,
    export custom_flags: boolean,
    export commands: [&Command],
}

export let go = &Command { usage_line: "x", long: "X is a tool for managing X source code." }

// Command.lookup returns the subcommand with the given name, if any.
// Otherwise it returns nil.
// Lookup ignores any subcommand `sub` that has sub.Commands.length() == 0 and sub.Run == nil.
// Such subcommands are only for use as arguments to "help".
export function (c: &Command).lookup(name: string) -> &Command {
    for sub in c.commands {
        if sub.name() == name and (sub.commands.length() > 0 or sub.runnable()) {
            return sub
        }
    }
    return nil
}

// has_flag reports whether a command or any of its subcommands contain the given
// flag.
function has_flag(mutable c: &Command, name: string) -> boolean {
    {
        let f = c.flag.lookup(name)
        if f != nil {
            return true
        }
    }
    for sub in c.commands {
        if has_flag(sub, name) {
            return true
        }
    }
    return false
}

// Command.long_name returns the command's long name: all the words in the usage line between "go" and a flag or argument,
export function (c: &Command).long_name() -> string {
    let mutable name = c.usage_line
    {
        let i = strings::index(name, " [")
        if i >= 0 {
            name = name[..<i]
        }
    }
    if name == "go" or name == "x" {
        return ""
    }
    if strings::has_prefix(name, "x ") {
        return strings::trim_prefix(name, "x ")
    }
    return strings::trim_prefix(name, "go ")
}

// Command.name returns the command's short name: the last word in the usage line before a flag or argument.
export function (mutable c: &Command).name() -> string {
    let mutable name = c.long_name()
    {
        let i = strings::last_index(name, " ")
        if i >= 0 {
            name = name[i + 1..]
        }
    }
    return name
}

export function (mutable c: &Command).usage() {
    fmt::fprintf(os::stderr, "usage: %s\n", c.usage_line)
    fmt::fprintf(os::stderr, "Run 'x help %s' for details.\n", c.long_name())
    set_exit_status(2)
    exit()
}

// Command.runnable reports whether the command can be run; otherwise
// it is a documentation pseudo-command such as importpath.
export function (c: &Command).runnable() -> boolean {
    return c.run != nil
}

let mutable at_exit_funcs: [() -> unit]

export function at_exit(f: () -> unit) {
    at_exit_funcs = at_exit_funcs.appending(f)
}

export function exit() {
    for f in at_exit_funcs {
        f()
    }
    os::exit(exit_status)
}

export function fatalf(format: string, args: [any]...) {
    errorf(format, args...)
    exit()
}

export function errorf(format: string, args: [any]...) {
    log::printf(format, args...)
    set_exit_status(1)
}

export function exit_if_errors() {
    if exit_status != 0 {
        exit()
    }
}

export function error_val(err: Error) {
    if err != nil and reflect::type_of(err).string() == "*errors.joinError" {
        for e in (assert_as<interface { function unwrap() -> [Error] }>(err)).unwrap() {
            error_val(e)
        }
        return
    }
    errorf("go: %v", err)
}

export function fatal(err: Error) {
    error_val(err)
    exit()
}

let mutable exit_status = 0

let mutable exit_mu: sync::Mutex

// set_exit_status sets exit status to n if
// n is higher than the current exit status.
export function set_exit_status(n: integer) {
    exit_mu.lock()
    if exit_status < n {
        exit_status = n
    }
    exit_mu.unlock()
}

// get_exit_status reports the current exit status.
export function get_exit_status() -> integer {
    return exit_status
}

// run runs the command, with stdout and stderr
// connected to the go command's own stdout and stderr.
// If the command fails, Run reports the error using Errorf.
export function run(cmdargs: [any]...) {
    {
        let err = run_err(cmdargs...)
        if err != nil {
            errorf("%v", err)
        }
    }
}

// Run runs the command, with stdout and stderr
// connected to the go command's own stdout and stderr.
// If the command fails, RunErr returns the error, which
// may be an *exec.ExitError.
export function run_err(cmdargs: [any]...) -> Error {
    let cmdline = str::string_list(cmdargs...)
    if cfg::build_n or cfg::build_x {
        fmt::printf("%s\n", strings::join(cmdline, " "))
        if cfg::build_n {
            return nil
        }
    }
    let mutable cmd = exec::command(cmdline[0], cmdline[1..]...)
    cmd.stdout = os::stdout
    cmd.stderr = os::stderr
    return cmd.run()
}

// run_stdin is like run but connects Stdin. It retries if it encounters an ETXTBSY.
export function run_stdin(cmdline: [string]) {
    let mutable env = slices::clip(cfg::orig_env)
    env = append_path(env)
    for try in 0..<3 {
        let mutable cmd = exec::command(cmdline[0], cmdline[1..]...)
        cmd.stdin = os::stdin
        cmd.stdout = os::stdout
        cmd.stderr = os::stderr
        cmd.env = env
        start_sig_handlers()
        let err = cmd.run()
        if err == nil {
            break
        }
        if not is_etxtbsy(err) {
            errorf("%v", err)
            break
        }
        time::sleep((100 * time::MILLISECOND) << (try as uint))
    }
}

// usage is the usage-reporting function, filled in by package main
// but here for reference by other packages.
export let mutable usage: () -> unit
