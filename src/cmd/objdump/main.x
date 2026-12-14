// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Objdump disassembles executable files.
//
// Usage:
//
//	go tool objdump [-s symregexp] binary
//
// Objdump prints a disassembly of all text symbols (code) in the binary.
// If the -s option is present, objdump only disassembles
// symbols with names matching the regular expression.
//
// Alternate usage:
//
//	go tool objdump binary start end
//
// In this mode, objdump disassembles the binary starting at the start address and
// stopping at the end address. The start and end addresses are program
// counters written in hexadecimal with optional leading 0x prefix.
// In this mode, objdump prints a sequence of stanzas of the form:
//
//	file:line
//	 address: assembly
//	 address: assembly
//	 ...
//
// Each stanza gives the disassembly for a contiguous range of addresses
// all mapped to the same original source file and line number.
// This mode is intended for use by pprof.

// Translated from go1.27.5 src/cmd/objdump/main.go
module main

import flag
import fmt
import log
import os
import regexp
import strconv
import strings
import cmd.internal.disasm
import cmd.internal.objfile
import cmd.internal.telemetry.counter

let print_code = flag::bool_val("S", false, "print Go code alongside assembly")

let symregexp = flag::string_val("s", "", "only dump symbols matching this regexp")

let gnu_asm = flag::bool_val("gnu", false, "print GNU assembly next to Go assembly (where supported)")

let mutable sym_re: &regexp::Regexp

function usage() {
    fmt::fprintf(os::stderr, "usage: go tool objdump [-S] [-gnu] [-s symregexp] binary [start end]\n\n")
    flag::print_defaults()
    os::exit(2)
}

function main() {
    log::set_flags(0)
    log::set_prefix("objdump: ")
    counter::open()
    flag::usage = usage
    flag::parse()
    counter::inc("objdump/invocations")
    counter::count_flags("objdump/flag:", *flag::command_line)
    if flag::n_arg() != 1 and flag::n_arg() != 3 {
        usage()
    }
    if *symregexp != "" {
        let (re, err) = regexp::compile(*symregexp)
        if err != nil {
            log::fatalf("invalid -s regexp: %v", err)
        }
        sym_re = re
    }
    let (mutable f, mutable err) = objfile::open(flag::arg(0))
    if err != nil {
        log::fatal(err)
    }
    defer f.close()
    let mutable dis: &disasm::Disasm = nil
    (dis, err) = disasm::disasm_for_file(f)
    if err != nil {
        log::fatalf("disassemble %s: %v", flag::arg(0), err)
    }
    when flag::n_arg() is {
        1 => {
            dis.print(os::stdout, sym_re, 0, ~(0 as uint64), *print_code, *gnu_asm)
        }
        3 => {
            let (start, mutable err) = strconv::parse_uint(strings::trim_prefix(flag::arg(1), "0x"), 16, 64)
            if err != nil {
                log::fatalf("invalid start PC: %v", err)
            }
            let mutable end: uint64 = 0
            (end, err) = strconv::parse_uint(strings::trim_prefix(flag::arg(2), "0x"), 16, 64)
            if err != nil {
                log::fatalf("invalid end PC: %v", err)
            }
            dis.print(os::stdout, sym_re, start, end, *print_code, *gnu_asm)
        }
        _ => {
            usage()
        }
    }
}
