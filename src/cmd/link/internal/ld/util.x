// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/link/internal/ld/util.go
module ld

import cmd.link.internal.loader
import encoding.binary
import fmt
import os

let mutable at_exit_funcs: [() -> unit] = nil

export function at_exit(f: () -> unit) {
    at_exit_funcs = at_exit_funcs.appending(f)
}

// run_at_exit_funcs runs the queued set of AtExit functions.
function run_at_exit_funcs() {
    {
        let mutable i = at_exit_funcs.length() - 1
        while i >= 0 {
            at_exit_funcs[i]()
            i -= 1
        }
    }
    at_exit_funcs = nil
}

// exit exits with code after executing all atExitFuncs.
export function exit(code: integer) {
    run_at_exit_funcs()
    os::exit(code)
}

// exitf logs an error message then calls Exit(2).
export function exitf(format: string, a: [any]...) {
    fmt::fprintf(os::stderr, os::args[0] + ": " + format + "\n", a...)
    nerrors += 1
    if *flag_h {
        panic("error")
    }
    exit(2)
}

// after_error_action updates 'nerrors' on error and invokes exit or
// panics in the proper circumstances.
function after_error_action() {
    nerrors += 1
    if *flag_h {
        panic("error")
    }
    if nerrors > 20 and not (*flag_all_errors) {
        exitf("too many errors")
    }
}

// errorf logs an error message without a specific symbol for context.
// Use ctxt.Errorf when possible.
// If more than 20 errors have been printed, exit with an error.
// Logging an error means that on exit cmd/link will delete any
// output file and return a non-zero error code.
export function errorf(mutable format: string, args: [any]...) {
    format += "\n"
    fmt::fprintf(os::stderr, format, args...)
    after_error_action()
}

// Link.errorf method logs an error message.
// If more than 20 errors have been printed, exit with an error.
// Logging an error means that on exit cmd/link will delete any
// output file and return a non-zero error code.
export function (mutable ctxt: &Link).errorf(s: loader::Sym, mutable format: string, args: [any]...) {
    if ctxt.loader != nil {
        ctxt.loader.errorf(s, format, args...)
        return
    }
    format = fmt::sprintf("sym %d: %s", s, format)
    format += "\n"
    fmt::fprintf(os::stderr, format, args...)
    after_error_action()
}

function artrim(x: [byte]) -> string {
    let mutable i = 0
    let mutable j = x.length()
    while i < x.length() and x[i] == ' ' {
        i += 1
    }
    while j > i and x[j - 1] == ' ' {
        j -= 1
    }
    return x[i..<j] as string
}

function stringtouint32(mutable x: [uint32], mutable s: string) {
    {
        let mutable i = 0
        while s.length() > 0 {
            let buf: [byte; 4] = ([byte; 4])::zero()
            s = s[buf[..].copy_from(s)..]
            x[i] = binary::little_endian.uint32(buf[..])
            i += 1
        }
    }
}
