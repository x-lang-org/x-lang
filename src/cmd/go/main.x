// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:generate go test cmd/go -v -run=^TestDocsUpToDate$ -fixdocs

// X 0.0.1 — src/cmd/go/main.x
module main

import context
import flag
import fmt
import internal.buildcfg
import log
import os
import path.filepath
import runtime.trace as rtrace
import slices
import strings
import cmd.go.internal.base
import cmd.go.internal.bug
import cmd.go.internal.cfg
import cmd.go.internal.clean
import cmd.go.internal.doc
import cmd.go.internal.envcmd
import cmd.go.internal.fmtcmd
import cmd.go.internal.generate
import cmd.go.internal.help
import cmd.go.internal.list
import cmd.go.internal.modcmd
import cmd.go.internal.modfetch
import cmd.go.internal.modget
import cmd.go.internal.modload
import cmd.go.internal.run
import cmd.go.internal.telemetrycmd
import cmd.go.internal.telemetrystats
import cmd.go.internal.test
import cmd.go.internal.tool
import cmd.go.internal.toolchain
import cmd.go.internal.trace
import cmd.go.internal.version
import cmd.go.internal.vet
import cmd.go.internal.work
import cmd.go.internal.workcmd
import cmd.internal.telemetry
import cmd.internal.telemetry.counter

function init() {
    base::go.commands = [
        bug::cmd_bug, work::cmd_build, clean::cmd_clean, doc::cmd_doc, envcmd::cmd_env,
        vet::cmd_fix, fmtcmd::cmd_fmt, generate::cmd_generate, modget::cmd_get, work::cmd_install,
        list::cmd_list, modcmd::cmd_mod, run::cmd_run, telemetrycmd::cmd_telemetry, test::cmd_test,
        tool::cmd_tool, version::cmd_version, vet::cmd_vet, workcmd::cmd_work,
        help::help_build_constraint, help::help_build_json, help::help_buildmode, help::help_c,
        help::help_cache, help::help_environment, help::help_file_type, help::help_go_auth,
        modload::help_go_mod, help::help_gopath, modfetch::help_goproxy, help::help_import_path,
        modload::help_modules, modfetch::help_module_auth, help::help_packages,
        modfetch::help_private, test::help_testflag, test::help_testfunc, modget::help_vcs
    ]
}

let mutable counter_errors_gopath_entry_relative = counter::new("go/errors:gopath-entry-relative")

function main() {
    main_inner()
}

function main_inner() {
    log::set_flags(0)
    telemetry::maybe_child()
    let cmd_is_go_telemetry_off_1 = cmd_is_go_telemetry_off()
    if not cmd_is_go_telemetry_off_1 {
        counter::open()
    }
    handle_chdir_flag()
    toolchain::select()
    if not cmd_is_go_telemetry_off_1 {
        telemetry::maybe_parent()
    }
    flag::usage = base::usage
    flag::parse()
    counter::inc("go/invocations")
    counter::count_flags("go/flag:", *flag::command_line)
    let args = flag::args()
    if args.length() < 1 {
        base::usage()
    }
    cfg::cmd_name = args[0]
    if args[0] == "help" {
        counter::inc("go/subcommand:" + strings::join(([string]) { "help" }.extend(args[1..]), "-"))
        help::help(os::stdout, args[1..])
        return
    }
    if cfg::goroot == "" {
        fmt::fprintf(os::stderr, "go: cannot find GOROOT directory: 'go' binary is trimmed and GOROOT is not set\n")
        os::exit(2)
    }
    {
        let (fi, err) = os::stat(cfg::goroot)
        if err != nil or not fi.is_dir() {
            fmt::fprintf(os::stderr, "go: cannot find GOROOT directory: %v\n", cfg::goroot)
            os::exit(2)
        }
    }
    when strings::to_lower(cfg::goroot) is {
        "/usr/local/go" => {
            counter::inc("go/goroot:usr-local-go")
        }
        "/usr/lib/go" => {
            counter::inc("go/goroot:usr-lib-go")
        }
        "/usr/lib/golang" => {
            counter::inc("go/goroot:usr-lib-golang")
        }
        "c:\\program files\\go" => {
            counter::inc("go/goroot:program-files-go")
        }
        "c:\\program files (x86)\\go" => {
            counter::inc("go/goroot:program-files-x86-go")
        }
        _ => {
            counter::inc("go/goroot:other")
        }
    }
    {
        let gopath = cfg::build_context.gopath
        if filepath::clean(gopath) == filepath::clean(cfg::goroot) {
            fmt::fprintf(os::stderr, "warning: both GOPATH and GOROOT are the same directory (%s); see https://go.dev/wiki/InstallTroubleshooting\n", gopath)
        } else {
            for p in filepath::split_list(gopath) {
                if p == "" {
                    continue
                }
                if strings::has_prefix(p, "~") {
                    fmt::fprintf(os::stderr, "go: GOPATH entry cannot start with shell metacharacter '~': %q\n", p)
                    os::exit(2)
                }
                if not filepath::is_abs(p) {
                    if cfg::getenv("GOPATH") == "" {
                        cfg::build_context.gopath = ""
                    } else {
                        counter_errors_gopath_entry_relative.inc()
                        fmt::fprintf(os::stderr, "go: GOPATH entry is relative; must be absolute path: %q.\nFor more details see: 'go help gopath'\n", p)
                        os::exit(2)
                    }
                }
            }
        }
    }
    let (cmd, used) = lookup_cmd(args)
    cfg::cmd_name = strings::join(args[..<used], " ")
    if cmd.commands.length() > 0 {
        if used >= args.length() {
            help::print_usage(os::stderr, cmd)
            base::set_exit_status(2)
            base::exit()
        }
        if args[used] == "help" {
            counter::inc("go/subcommand:" + strings::replace_all(cfg::cmd_name, " ", "-") + "-" + strings::join(args[used..], "-"))
            help::help(os::stdout, slices::clip(args[..<used]).extend(args[used + 1..]))
            base::exit()
        }
        let mutable help_arg = ""
        if used > 0 {
            help_arg += " " + strings::join(args[..<used], " ")
        }
        let mutable cmd_name = cfg::cmd_name
        if cmd_name == "" {
            cmd_name = args[0]
        }
        counter::inc("go/subcommand:unknown")
        fmt::fprintf(os::stderr, "go %s: unknown command\nRun 'go help%s' for usage.\n", cmd_name, help_arg)
        base::set_exit_status(2)
        base::exit()
    }
    if cfg::cmd_name != "tool" {
        counter::inc("go/subcommand:" + strings::replace_all(cfg::cmd_name, " ", "-"))
    }
    telemetrystats::increment()
    invoke(cmd, args[used - 1..])
    base::exit()
}

// cmd_is_go_telemetry_off reports whether the command is "go telemetry off". This
// is used to decide whether to disable the opening of counter files. See #69269.
function cmd_is_go_telemetry_off() -> boolean {
    let mutable rest_args = os::args[1..]
    let skip_chdir_flag = function() {
        if rest_args.length() == 0 {
            return
        }
        {
            let a = rest_args[0]
            when {
                a == "-C" | a == "--C" => {
                    if rest_args.length() < 2 {
                        rest_args = nil
                        return
                    }
                    rest_args = rest_args[2..]
                }
                strings::has_prefix(a, "-C=") | strings::has_prefix(a, "--C=") => {
                    rest_args = rest_args[1..]
                }
            }
        }
    }
    skip_chdir_flag()
    let (cmd, used) = lookup_cmd(rest_args)
    if cmd != telemetrycmd::cmd_telemetry {
        return false
    }
    rest_args = rest_args[used..]
    skip_chdir_flag()
    return rest_args.length() == 1 and rest_args[0] == "off"
}

// lookup_cmd interprets the initial elements of args
// to find a command to run (cmd.Runnable() == true)
// or else a command group that ran out of arguments
// or had an unknown subcommand (cmd.Commands.length() > 0).
// It returns that command and the number of elements of args
// that it took to arrive at that command.
function lookup_cmd(args: [string]) -> (&base::Command, integer) {
    let mutable cmd: &base::Command = nil
    let mutable used: integer = 0
    cmd = base::go
    while used < args.length() {
        let mutable c = cmd.lookup(args[used])
        if c == nil {
            break
        }
        if c.runnable() {
            cmd = c
            used += 1
            break
        }
        if c.commands.length() > 0 {
            cmd = c
            used += 1
            if used >= args.length() or args[0] == "help" {
                break
            }
            continue
        }
        break
    }
    return (cmd, used)
}

function invoke(mutable cmd: &base::Command, mutable args: [string]) {
    if cmd != envcmd::cmd_env {
        buildcfg::check()
        if cfg::experiment_err != nil {
            base::fatal(cfg::experiment_err)
        }
    }
    cfg::orig_env = toolchain::filter_env(os::environ())
    cfg::cmd_env = envcmd::mk_env()
    for env in cfg::cmd_env {
        if os::getenv(env.name) != env.value {
            os::setenv(env.name, env.value)
        }
    }
    cmd.flag.usage = function() {
        cmd.usage()
    }
    if cmd.custom_flags {
        args = args[1..]
    } else {
        base::set_from_goflags(&cmd.flag)
        cmd.flag.parse(args[1..])
        let flag_counter_prefix = "go/" + strings::replace_all(cfg::cmd_name, " ", "-") + "/flag"
        counter::count_flags(flag_counter_prefix + ":", cmd.flag)
        counter::count_flag_value(flag_counter_prefix + "/", cmd.flag, "buildmode")
        args = cmd.flag.args()
    }
    if cfg::debug_runtime_trace != "" {
        let (mutable f, err) = os::create(cfg::debug_runtime_trace)
        if err != nil {
            base::fatalf("creating trace file: %v", err)
        }
        {
            let err = rtrace::start(f)
            if err != nil {
                base::fatalf("starting event trace: %v", err)
            }
        }
        defer function() {
            rtrace::stop()
            f.close()
        }()
    }
    let mutable ctx = maybe_start_trace(context::background())
    let (_re_0_0, mutable span) = trace::start_span(ctx, fmt::sprint("Running ", cmd.name(), " command"))
    ctx = _re_0_0
    cmd.run(ctx, cmd, args)
    span.done()
}

function init() {
    base::usage = main_usage
}

function main_usage() {
    help::print_usage(os::stderr, base::go)
    os::exit(2)
}

function maybe_start_trace(pctx: context::Context) -> context::Context {
    if cfg::debug_trace == "" {
        return pctx
    }
    let (ctx, close, err) = trace::start(pctx, cfg::debug_trace)
    if err != nil {
        base::fatalf("failed to start trace: %v", err)
    }
    base::at_exit(function() {
        {
            let err = close()
            if err != nil {
                base::fatalf("failed to stop trace: %v", err)
            }
        }
    })
    return ctx
}

// handle_chdir_flag handles the -C flag before doing anything else.
// The -C flag must be the first flag on the command line, to make it easy to find
// even with commands that have custom flag parsing.
// handleChdirFlag handles the flag by chdir'ing to the directory
// and then removing that flag from the command line entirely.
// We have to handle the -C flag this way for two reasons:
// 1. Toolchain selection needs to be in the right directory to look for go.mod and go.work.
// 2. A toolchain switch later on reinvokes the new go command with the same arguments.
// The parent toolchain has already done the chdir; the child must not try to do it again.
function handle_chdir_flag() {
    let (_, mutable used) = lookup_cmd(os::args[1..])
    used += 1
    if used >= os::args.length() {
        return
    }
    let mutable dir: string = ""
    {
        let a = os::args[used]
        when {
            a == "-C" | a == "--C" => {
                if used + 1 >= os::args.length() {
                    return
                }
                dir = os::args[used + 1]
                os::args = slices::delete(os::args, used, used + 2)
            }
            strings::has_prefix(a, "-C=") | strings::has_prefix(a, "--C=") => {
                (_, dir, _) = strings::cut(a, "=")
                os::args = slices::delete(os::args, used, used + 1)
            }
            _ => {
                return
            }
        }
    }
    counter::inc("go/flag:C")
    {
        let err = os::chdir(dir)
        if err != nil {
            base::fatalf("go: %v", err)
        }
    }
}
