// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package flags implements top-level flags and the usage message for the assembler.

// X 0.0.2 — src/cmd/asm/internal/flags/flags.x
module flags

import cmd.internal.obj
import cmd.internal.objabi
import flag
import fmt
import os
import path.filepath
import strings

export let debug = flag::bool_val("debug", false, "dump instructions as they are parsed")

export let mutable output_file = flag::string_val("o", "", "output file; default foo.o for /a/b/c/foo.s as first argument")

export let trim_path = flag::string_val("trimpath", "", "remove prefix from recorded source file paths")

export let shared = flag::bool_val("shared", false, "generate code that can be linked into a shared library")

export let dynlink = flag::bool_val("dynlink", false, "support references to Go symbols defined in other shared libraries")

export let linkshared = flag::bool_val("linkshared", false, "generate code that will be linked against Go shared libraries")

export let all_errors = flag::bool_val("e", false, "no limit on number of errors reported")

export let sym_ab_is = flag::bool_val("gensymabis", false, "write symbol ABI information to output file, don't assemble")

export let importpath = flag::string_val("p", obj::UNLINKABLE_PKG, "set expected package import to path")

export let spectre = flag::string_val("spectre", "", "enable spectre mitigations in `list` (all, ret)")

export let std = flag::bool_val("std", false, "building standard library")

export let mutable debug_flags: struct { export compress_instructions: integer `help:"use compressed instructions when possible (if supported by architecture)"`, export may_more_stack: string `help:"call named function before all stack growth checks"`, export pc_tab: string `help:"print named pc-value table\nOne of: pctospadj, pctofile, pctoline, pctoinline, pctopcdata"` }

export let mutable d: MultiFlag

export let mutable i: MultiFlag

export let mutable print_out: integer

export let mutable debug_v: boolean

function init() {
    flag::var(&d, "D", "predefined symbol with optional simple value -D=identifier=value; can be set multiple times")
    flag::var(&i, "I", "include directory; can be set multiple times")
    flag::bool_var(&debug_v, "v", false, "print debug output")
    flag::var(objabi::new_debug_flag(&debug_flags, nil), "d", "enable debugging settings; try -d help")
    objabi::add_version_flag()
    objabi::flagcount("S", "print assembly and machine code", &print_out)
    debug_flags.compress_instructions = 1
}

// MultiFlag allows setting a value multiple times to collect a list, as in -I=dir1 -I=dir2.
export type MultiFlag = [string]

export function (m: &MultiFlag).string() -> string {
    if (*m).length() == 0 {
        return ""
    }
    return fmt::sprint(*m)
}

export function (mutable m: &MultiFlag).set(val: string) -> Error {
    *m = (*m).appending(val)
    return nil
}

export function usage() {
    fmt::fprintf(os::stderr, "usage: asm [options] file.s ...\n")
    fmt::fprintf(os::stderr, "Flags:\n")
    flag::print_defaults()
    os::exit(2)
}

export function parse() {
    objabi::flagparse(usage)
    if flag::n_arg() == 0 {
        flag::usage()
    }
    if *output_file == "" {
        if flag::n_arg() != 1 {
            flag::usage()
        }
        let mutable input = filepath::base(flag::arg(0))
        input = strings::trim_suffix(input, ".s")
        *output_file = fmt::sprintf("%s.o", input)
    }
}
