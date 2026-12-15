// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/cmd/covdata/covdata.x
module main

import cmd.internal.cov
import cmd.internal.pkgpattern
import cmd.internal.telemetry.counter
import flag
import fmt
import os
import runtime
import runtime.pprof
import strings

let verbflag = flag::int_val("v", 0, "Verbose trace output level")

let hflag = flag::bool_val("h", false, "Panic on fatal errors (for stack trace)")

let hwflag = flag::bool_val("hw", false, "Panic on warnings (for stack trace)")

let indirsflag = flag::string_val("i", "", "Input dirs to examine (comma separated)")

let pkgpatflag = flag::string_val("pkg", "", "Restrict output to package(s) matching specified package pattern.")

let cpuprofileflag = flag::string_val("cpuprofile", "", "Write CPU profile to specified file")

let memprofileflag = flag::string_val("memprofile", "", "Write memory profile to specified file")

let memprofilerateflag = flag::int_val("memprofilerate", 0, "Set memprofile sampling rate to value")

let mutable matchpkg: (string) -> boolean

let mutable at_exit_funcs: [() -> unit]

function at_exit(f: () -> unit) {
    at_exit_funcs = at_exit_funcs.appending(f)
}

export function exit(code: integer) {
    {
        let mutable i = at_exit_funcs.length() - 1
        while i >= 0 {
            let f = at_exit_funcs[i]
            at_exit_funcs = at_exit_funcs[..<i]
            f()
            i -= 1
        }
    }
    os::exit(code)
}

function dbgtrace(vlevel: integer, s: string, a: [any]...) {
    if *verbflag >= vlevel {
        fmt::printf(s, a...)
        fmt::printf("\n")
    }
}

function warn(s: string, a: [any]...) {
    fmt::fprintf(os::stderr, "warning: ")
    fmt::fprintf(os::stderr, s, a...)
    fmt::fprintf(os::stderr, "\n")
    if *hwflag {
        panic("unexpected warning")
    }
}

function fatal(s: string, a: [any]...) {
    fmt::fprintf(os::stderr, "error: ")
    fmt::fprintf(os::stderr, s, a...)
    fmt::fprintf(os::stderr, "\n")
    if *hflag {
        panic("fatal error")
    }
    exit(1)
}

function usage(msg: string) {
    if msg.length() > 0 {
        fmt::fprintf(os::stderr, "error: %s\n", msg)
    }
    fmt::fprintf(os::stderr, "usage: go tool covdata [command]\n")
    fmt::fprintf(os::stderr, "\nCommands are:\n\ntextfmt     convert coverage data to textual format\npercent     output total percentage of statements covered\npkglist     output list of package import paths\nfunc        output coverage profile information for each function\nmerge       merge data files together\nsubtract    subtract one set of data files from another set\nintersect   generate intersection of two sets of data files\ndebugdump   dump data in human-readable format for debugging purposes\n")
    fmt::fprintf(os::stderr, "\nFor help on a specific subcommand, try:\n")
    fmt::fprintf(os::stderr, "\ngo tool covdata <cmd> -help\n")
    exit(2)
}

interface CovOperation extends cov::CovDataVisitor {
    function setup()
    function usage(_: string)
}

const FUNC_MODE = "func"

const MERGE_MODE = "merge"

const INTERSECT_MODE = "intersect"

const SUBTRACT_MODE = "subtract"

const PERCENT_MODE = "percent"

const PKGLIST_MODE = "pkglist"

const TEXTFMT_MODE = "textfmt"

const DEBUG_DUMP_MODE = "debugdump"

function main() {
    main_inner()
}

function main_inner() {
    counter::open()
    if os::args.length() < 2 {
        usage("missing command selector")
    }
    let mutable op: CovOperation = nil
    let cmd = os::args[1]
    when cmd is {
        MERGE_MODE => {
            op = make_merge_op()
        }
        DEBUG_DUMP_MODE => {
            op = make_dump_op(DEBUG_DUMP_MODE)
        }
        TEXTFMT_MODE => {
            op = make_dump_op(TEXTFMT_MODE)
        }
        PERCENT_MODE => {
            op = make_dump_op(PERCENT_MODE)
        }
        FUNC_MODE => {
            op = make_dump_op(FUNC_MODE)
        }
        PKGLIST_MODE => {
            op = make_dump_op(PKGLIST_MODE)
        }
        SUBTRACT_MODE => {
            op = make_subtract_intersect_op(SUBTRACT_MODE)
        }
        INTERSECT_MODE => {
            op = make_subtract_intersect_op(INTERSECT_MODE)
        }
        _ => {
            usage(fmt::sprintf("unknown command selector %q", cmd))
        }
    }
    os::args = os::args[..<1].extend(os::args[2..])
    flag::usage = function() {
        op.usage("")
    }
    flag::parse()
    counter::inc("covdata/invocations")
    counter::count_flags("covdata/flag:", *flag::command_line)
    dbgtrace(1, "starting mode-independent setup")
    if flag::n_arg() != 0 {
        op.usage("unknown extra arguments")
    }
    if *pkgpatflag != "" {
        let pats = strings::split(*pkgpatflag, ",")
        let mutable matchers = ([(string) -> boolean])::with_length(0)
        for p in pats {
            if p == "" {
                continue
            }
            let f = pkgpattern::match_simple_pattern(p)
            matchers = matchers.appending(f)
        }
        matchpkg = function(name: string) -> boolean {
            for f in matchers {
                if f(name) {
                    return true
                }
            }
            return false
        }
    }
    if *cpuprofileflag != "" {
        let (mutable f, mutable err) = os::create(*cpuprofileflag)
        if err != nil {
            fatal("%v", err)
        }
        {
            let err = pprof::start_cpu_profile(f)
            if err != nil {
                fatal("%v", err)
            }
        }
        at_exit(function() {
            pprof::stop_cpu_profile()
            {
                err = f.close()
                if err != nil {
                    fatal("error closing cpu profile: %v", err)
                }
            }
        })
    }
    if *memprofileflag != "" {
        if *memprofilerateflag != 0 {
            runtime::mem_profile_rate = *memprofilerateflag
        }
        let (mutable f, mutable err) = os::create(*memprofileflag)
        if err != nil {
            fatal("%v", err)
        }
        at_exit(function() {
            runtime::gc()
            const WRITE_LEGACY_FORMAT = 1
            {
                let err = pprof::lookup("heap").write_to(f, WRITE_LEGACY_FORMAT)
                if err != nil {
                    fatal("%v", err)
                }
            }
            {
                err = f.close()
                if err != nil {
                    fatal("error closing memory profile: %v", err)
                }
            }
        })
    } else {
        runtime::mem_profile_rate = 0
    }
    op.setup()
    dbgtrace(1, "starting perform")
    let indirs = strings::split(*indirsflag, ",")
    let vis = op as cov::CovDataVisitor
    let mutable flags: cov::CovDataReaderFlags = 0
    if *hflag {
        flags |= cov::PANIC_ON_ERROR
    }
    if *hwflag {
        flags |= cov::PANIC_ON_WARNING
    }
    let mutable reader = cov::make_cov_data_reader(vis, indirs, *verbflag, flags, matchpkg)
    let mutable st = 0
    {
        let err = reader.visit()
        if err != nil {
            fmt::fprintf(os::stderr, "error: %v\n", err)
            st = 1
        }
    }
    dbgtrace(1, "leaving main")
    exit(st)
}
