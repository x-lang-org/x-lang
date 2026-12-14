// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/vet/vetflag.go
module vet

import bytes
import encoding.json
import errors
import flag
import fmt
import log
import os
import os.exec
import path.filepath
import strings
import cmd.go.internal.base
import cmd.go.internal.cmdflag
import cmd.go.internal.work

// tool_flag specifies the vet/fix command to run.
// Any toolFlag that supports the (unpublished) vet
// command-line protocol may be supplied; see
// golang.org/x/tools/go/analysis/unitchecker for the
// sole implementation. It is also used by tests.
// The default behavior ("") runs 'go tool {vet,fix}'.
// Do not access this flag directly; use `parse_tool_flag`.
let mutable tool_flag: string = ""

let mutable diff_flag: boolean = false

let mutable json_flag: boolean = false

let mutable context_flag = -1

function add_flags(mutable cmd: &base::Command) {
    work::add_build_flags(cmd, work::OMIT_JSON_FLAG)
    cmd.flag.string_var(&tool_flag, cmd.name() + "tool", "", "")
    cmd.flag.bool_var(&diff_flag, "diff", false, "print diff instead of applying it")
    cmd.flag.bool_var(&json_flag, "json", false, "print diagnostics and fixes as JSON")
    cmd.flag.int_var(&context_flag, "c", -1, "display offending line with this many lines of context")
}

// parse_tool_flag scans args for -{vet,fix}tool and returns the effective tool filename.
function parse_tool_flag(mutable cmd: &base::Command, args: [string]) -> string {
    let tool_flag_name = cmd.name() + "tool"
    for (i, arg) in args {
        if arg == "-" + tool_flag_name or arg == "--" + tool_flag_name {
            if i + 1 >= args.length() {
                log::fatalf("%s requires a filename", arg)
            }
            tool_flag = args[i + 1]
            break
        } else if strings::has_prefix(arg, "-" + tool_flag_name + "=") or strings::has_prefix(arg, "--" + tool_flag_name + "=") {
            tool_flag = arg[strings::index_byte(arg, '=') + 1..]
            break
        }
    }
    if tool_flag != "" {
        let (tool, err) = filepath::abs(tool_flag)
        if err != nil {
            log::fatal(err)
        }
        return tool
    }
    return base::tool(cmd.name())
}

// tool_flags processes the command line, splitting it at the first non-flag
// into the list of flags and list of packages.
function tool_flags(mutable cmd: &base::Command, mutable args: [string]) -> ([string], [string]) {
    let mutable pass_to_tool: [string] = nil
    let mutable package_names: [string] = nil
    let tool = parse_tool_flag(cmd, args)
    work::vet_tool = tool
    let mutable out = &bytes::Buffer {}
    let mutable toolcmd = exec::command(tool, "-flags")
    toolcmd.stdout = out
    {
        let err = toolcmd.run()
        if err != nil {
            fmt::fprintf(os::stderr, "go: %s -flags failed: %v\n", tool, err)
            base::set_exit_status(2)
            base::exit()
        }
    }
    let mutable analysis_flags: [struct { export name: string, export bool: boolean, export usage: string }] = nil
    {
        let err = json::unmarshal(out.bytes(), &analysis_flags)
        if err != nil {
            fmt::fprintf(os::stderr, "go: can't unmarshal JSON from %s -flags: %v", tool, err)
            base::set_exit_status(2)
            base::exit()
        }
    }
    let mutable is_tool_flag = ({string: boolean})::with_capacity(analysis_flags.length())
    let mutable cf = cmd.flag
    for f in analysis_flags {
        if f.name == "c" {
            continue
        }
        is_tool_flag[f.name] = true
        if cf.lookup(f.name) == nil {
            if f.bool {
                cf.bool(f.name, false, "")
            } else {
                cf.string(f.name, "", "")
            }
        }
    }
    base::set_from_goflags(&cmd.flag)
    let mutable add_from_goflags = ({string: boolean})::new()
    cmd.flag.visit(function(f: &flag::Flag) {
        if is_tool_flag[f.name] {
            add_from_goflags[f.name] = true
        }
    })
    let mutable explicit_flags = ([string])::with_capacity(args.length())
    while args.length() > 0 {
        let (f, remaining_args, err) = cmdflag::parse_one(&cmd.flag, args)
        if errors::is(err, flag::err_help) {
            exit_with_usage(cmd)
        }
        if errors::is(err, cmdflag::err_flag_terminator) {
            package_names = remaining_args
            break
        }
        {
            let (_, ok) = errors::as_type<cmdflag::NonFlagError>(err)
            if ok {
                package_names = args
                break
            }
        }
        if err != nil {
            fmt::fprintln(os::stderr, err)
            exit_with_usage(cmd)
        }
        if is_tool_flag[f.name] {
            explicit_flags = explicit_flags.extend(args[..<args.length() - remaining_args.length()])
            add_from_goflags.remove(f.name)
        }
        args = remaining_args
    }
    cmd.flag.visit(function(f: &flag::Flag) {
        if add_from_goflags[f.name] {
            pass_to_tool = pass_to_tool.appending(fmt::sprintf("-%s=%s", f.name, f.value))
        }
    })
    pass_to_tool = pass_to_tool.extend(explicit_flags)
    return (pass_to_tool, package_names)
}

function exit_with_usage(mutable cmd: &base::Command) {
    fmt::fprintf(os::stderr, "usage: %s\n", cmd.usage_line)
    fmt::fprintf(os::stderr, "Run 'go help %s' for details.\n", cmd.long_name())
    let mutable tool = tool_flag
    if tool == "" {
        tool = "go tool " + cmd.name()
    }
    fmt::fprintf(os::stderr, "Run '%s help' for a full list of flags and analyzers.\n", tool)
    fmt::fprintf(os::stderr, "Run '%s -help' for an overview.\n", tool)
    base::set_exit_status(2)
    base::exit()
}
