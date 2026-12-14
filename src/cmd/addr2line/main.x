// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Addr2line is a minimal simulation of the GNU addr2line tool,
// just enough to support pprof.
//
// Usage:
//
//	go tool addr2line binary
//
// Addr2line reads hexadecimal addresses, one per line and with optional 0x prefix,
// from standard input. For each input address, addr2line prints two output lines,
// first the name of the function containing the address and second the file:line
// of the source code corresponding to that address.
//
// This tool is intended for use only by pprof; its interface may change or
// it may be deleted entirely in future releases.

// Translated from go1.27.5 src/cmd/addr2line/main.go
module main

import bufio
import flag
import fmt
import log
import os
import strconv
import strings
import cmd.internal.objfile
import cmd.internal.telemetry.counter

function print_usage(w: &os::File) {
    fmt::fprintf(w, "usage: addr2line binary\n")
    fmt::fprintf(w, "reads addresses from standard input and writes two lines for each:\n")
    fmt::fprintf(w, "\tfunction name\n")
    fmt::fprintf(w, "\tfile:line\n")
}

function usage() {
    print_usage(os::stderr)
    os::exit(2)
}

function main() {
    log::set_flags(0)
    log::set_prefix("addr2line: ")
    counter::open()
    if os::args.length() > 1 and os::args[1] == "--help" {
        print_usage(os::stdout)
        os::exit(0)
    }
    flag::usage = usage
    flag::parse()
    counter::inc("addr2line/invocations")
    counter::count_flags("addr2line/flag:", *flag::command_line)
    if flag::n_arg() != 1 {
        usage()
    }
    let (mutable f, mutable err) = objfile::open(flag::arg(0))
    if err != nil {
        log::fatal(err)
    }
    defer f.close()
    let mutable tab: objfile::Liner = nil
    (tab, err) = f.pc_line_table()
    if err != nil {
        log::fatalf("reading %s: %v", flag::arg(0), err)
    }
    let mutable stdin = bufio::new_scanner(os::stdin)
    let mutable stdout = bufio::new_writer(os::stdout)
    while stdin.scan() {
        let p = stdin.text()
        if strings::contains(p, ":") {
            fmt::fprintf(stdout, "!reverse translation not implemented\n")
            continue
        }
        let (pc, _) = strconv::parse_uint(strings::trim_prefix(p, "0x"), 16, 64)
        let (mutable file, mutable line, fn) = tab.pc_to_line(pc)
        let mutable name = "?"
        if fn != nil {
            name = fn.sym.name
        } else {
            file = "?"
            line = 0
        }
        fmt::fprintf(stdout, "%s\n%s:%d\n", name, file, line)
    }
    stdout.flush()
}
