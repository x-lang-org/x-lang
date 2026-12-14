// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/nm/nm.go
module main

import bufio
import flag
import fmt
import log
import os
import sort
import cmd.internal.objfile
import cmd.internal.telemetry.counter

const HELP_TEXT = "usage: go tool nm [options] file...\n  -n\n      an alias for -sort address (numeric),\n      for compatibility with other nm commands\n  -size\n      print symbol size in decimal between address and type\n  -sort {address,name,none,size}\n      sort output in the given order (default name)\n      size orders from largest to smallest\n  -type\n      print symbol type after name\n"

function usage() {
    fmt::fprint(os::stderr, HELP_TEXT)
    os::exit(2)
}

let mutable sort_order = flag::string_val("sort", "name", "")

let print_size = flag::bool_val("size", false, "")

let print_type = flag::bool_val("type", false, "")

let mutable file_prefix = false

function init() {
    flag::var(0 as Nflag, "n", "")
}

type Nflag = integer

export function (Nflag).is_bool_flag() -> boolean {
    return true
}

export function (Nflag).set(value: string) -> Error {
    if value == "true" {
        *sort_order = "address"
    }
    return nil
}

export function (Nflag).string() -> string {
    if *sort_order == "address" {
        return "true"
    }
    return "false"
}

function main() {
    log::set_flags(0)
    counter::open()
    flag::usage = usage
    flag::parse()
    counter::inc("nm/invocations")
    counter::count_flags("nm/flag:", *flag::command_line)
    when *sort_order is {
        "address" | "name" | "none" | "size" => {
        }
        _ => {
            fmt::fprintf(os::stderr, "nm: unknown sort order %q\n", *sort_order)
            os::exit(2)
        }
    }
    let args = flag::args()
    file_prefix = args.length() > 1
    if args.length() == 0 {
        flag::usage()
    }
    for file in args {
        nm(file)
    }
    os::exit(exit_code)
}

let mutable exit_code = 0

function errorf(format: string, args: [any]...) {
    log::printf(format, args...)
    exit_code = 1
}

function nm(file: string) {
    let (mutable f, err) = objfile::open(file)
    if err != nil {
        errorf("%v", err)
        return
    }
    defer f.close()
    let mutable w = bufio::new_writer(os::stdout)
    let entries = f.entries()
    let mutable found: boolean = false
    for e in entries {
        let (syms, err) = e.symbols()
        if err != nil {
            errorf("reading %s: %v", file, err)
        }
        if syms.length() == 0 {
            continue
        }
        found = true
        when *sort_order is {
            "address" => {
                sort::slice(syms, function(i: integer, j: integer) -> boolean {
                    return syms[i].addr < syms[j].addr
                })
            }
            "name" => {
                sort::slice(syms, function(i: integer, j: integer) -> boolean {
                    return syms[i].name < syms[j].name
                })
            }
            "size" => {
                sort::slice(syms, function(i: integer, j: integer) -> boolean {
                    return syms[i].size > syms[j].size
                })
            }
        }
        for sym in syms {
            if entries.length() > 1 {
                let name = e.name()
                if name == "" {
                    fmt::fprintf(w, "%s(%s):\t", file, "_go_.o")
                } else {
                    fmt::fprintf(w, "%s(%s):\t", file, name)
                }
            } else if file_prefix {
                fmt::fprintf(w, "%s:\t", file)
            }
            if sym.code == 'U' {
                fmt::fprintf(w, "%8s", "")
            } else {
                fmt::fprintf(w, "%8x", sym.addr)
            }
            if *print_size {
                fmt::fprintf(w, " %10d", sym.size)
            }
            fmt::fprintf(w, " %c %s", sym.code, sym.name)
            if *print_type and sym.type != "" {
                fmt::fprintf(w, " %s", sym.type)
            }
            fmt::fprintf(w, "\n")
        }
    }
    if not found {
        errorf("reading %s: no symbols", file)
    }
    w.flush()
}
