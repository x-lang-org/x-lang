// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/base/print.go
module base

import fmt
import internal.buildcfg
import internal.types.errors as errors_pkg
import os
import runtime.debug as debug_pkg
import sort
import strings
import cmd.internal.src
import cmd.internal.telemetry.counter

// An errorMsg is a queued error message, waiting to be printed.
struct ErrorMsg {
    pos: src::XPos,
    msg: string,
    code: errors_pkg::Code,
}

// pos is the current source position being processed,
// printed by Errorf, ErrorfLang, Fatalf, and Warnf.
export let mutable pos: src::XPos

let mutable error_msgs: [ErrorMsg]

let mutable num_errors: integer

let mutable num_syntax_errors: integer

// errors returns the number of errors reported.
export function errors() -> integer {
    return num_errors
}

// syntax_errors returns the number of syntax errors reported.
export function syntax_errors() -> integer {
    return num_syntax_errors
}

// add_error_msg adds a new errorMsg (which may be a warning) to errorMsgs.
function add_error_msg(pos: src::XPos, code: errors_pkg::Code, format: string, args: [any]...) {
    let mutable msg = fmt::sprintf(format, args...)
    if pos.is_known() {
        msg = fmt::sprintf("%v: %s", fmt_pos(pos), msg)
    }
    error_msgs = error_msgs.appending(ErrorMsg { pos: pos, msg: msg + "\n", code: code })
}

// fmt_pos formats pos as a file:line string.
export function fmt_pos(pos: src::XPos) -> string {
    if ctxt == nil {
        return "???"
    }
    return ctxt.outermost_pos(pos).format(flag.c == 0, flag.l == 1)
}

// ByPos sorts errors by source position.
type ByPos = [ErrorMsg]

export function (x: ByPos).len() -> integer {
    return x.length()
}

export function (x: ByPos).less(i: integer, j: integer) -> boolean {
    return x[i].pos.before(x[j].pos)
}

export function (mutable x: ByPos).swap(i: integer, j: integer) {
    (x[i], x[j]) = (x[j], x[i])
}

// flush_errors sorts errors seen so far by line number, prints them to stdout,
// and empties the errors array.
export function flush_errors() {
    if ctxt != nil and ctxt.bso != nil {
        ctxt.bso.flush()
    }
    if error_msgs.length() == 0 {
        return
    }
    if flag.lower_u == 0 {
        sort::stable(error_msgs as ByPos)
    }
    for (i, err) in error_msgs {
        if i == 0 or err.msg != error_msgs[i - 1].msg {
            fmt::print(err.msg)
        }
    }
    error_msgs = error_msgs[..<0]
}

// lasterror keeps track of the most recently issued error,
// to avoid printing multiple error messages on the same line.
let mutable lasterror: struct { syntax: src::XPos, other: src::XPos, msg: string }

// sameline reports whether two positions a, b are on the same line.
function sameline(a: src::XPos, b: src::XPos) -> boolean {
    let p = ctxt.pos_table.pos(a)
    let q = ctxt.pos_table.pos(b)
    return p.base() == q.base() and p.line() == q.line()
}

// errorf reports a formatted error at the current line.
export function errorf(format: string, args: [any]...) {
    errorf_at(pos, 0, format, args...)
}

// errorf_at reports a formatted error message at pos.
export function errorf_at(pos: src::XPos, code: errors_pkg::Code, format: string, args: [any]...) {
    let msg = fmt::sprintf(format, args...)
    if strings::has_prefix(msg, "syntax error") {
        num_syntax_errors += 1
        if sameline(lasterror.syntax, pos) {
            return
        }
        lasterror.syntax = pos
    } else {
        if sameline(lasterror.other, pos) and lasterror.msg == msg {
            return
        }
        lasterror.other = pos
        lasterror.msg = msg
    }
    add_error_msg(pos, code, "%s", msg)
    num_errors += 1
    hcrash()
    if num_errors >= 10 and flag.lower_e == 0 {
        flush_errors()
        fmt::printf("%v: too many errors\n", fmt_pos(pos))
        error_exit()
    }
}

// update_error_dot is a clumsy hack that rewrites the last error,
// if it was "LINE: undefined: NAME", to be "LINE: undefined: NAME in EXPR".
// It is used to give better error messages for dot (selector) expressions.
export function update_error_dot(line: string, name: string, expr: string) {
    if error_msgs.length() == 0 {
        return
    }
    let mutable e = &error_msgs[error_msgs.length() - 1]
    if strings::has_prefix(e.msg, line) and e.msg == fmt::sprintf("%v: undefined: %v\n", line, name) {
        e.msg = fmt::sprintf("%v: undefined: %v in %v\n", line, name, expr)
    }
}

// warn reports a formatted warning at the current line.
// In general the Go compiler does NOT generate warnings,
// so this should be used only when the user has opted in
// to additional output by setting a particular flag.
export function warn(format: string, args: [any]...) {
    warnf_at(pos, format, args...)
}

// warnf_at reports a formatted warning at pos.
// In general the Go compiler does NOT generate warnings,
// so this should be used only when the user has opted in
// to additional output by setting a particular flag.
export function warnf_at(pos: src::XPos, format: string, args: [any]...) {
    add_error_msg(pos, 0, format, args...)
    if flag.lower_m != 0 {
        flush_errors()
    }
}

// fatalf reports a fatal error - an internal problem - at the current line and exits.
// If other errors have already been printed, then Fatalf just quietly exits.
// (The internal problem may have been caused by incomplete information
// after the already-reported errors, so best to let users fix those and
// try again without being bothered about a spurious internal error.)
// But if no errors have been printed, or if -d panic has been specified,
// Fatalf prints the error as an "internal compiler error". In a released build,
// it prints an error asking to file a bug report. In development builds, it
// prints a stack trace.
// If -h has been specified, Fatalf panics to force the usual runtime info dump.
export function fatalf(format: string, args: [any]...) {
    fatalf_at(pos, format, args...)
}

let mutable bug_stack = counter::new_stack("compile/bug", 16)

// fatalf_at reports a fatal error - an internal problem - at pos and exits.
// If other errors have already been printed, then FatalfAt just quietly exits.
// (The internal problem may have been caused by incomplete information
// after the already-reported errors, so best to let users fix those and
// try again without being bothered about a spurious internal error.)
// But if no errors have been printed, or if -d panic has been specified,
// FatalfAt prints the error as an "internal compiler error". In a released build,
// it prints an error asking to file a bug report. In development builds, it
// prints a stack trace.
// If -h has been specified, FatalfAt panics to force the usual runtime info dump.
export function fatalf_at(pos: src::XPos, format: string, args: [any]...) {
    flush_errors()
    bug_stack.inc()
    if debug.panic != 0 or num_errors == 0 {
        fmt::printf("%v: internal compiler error: ", fmt_pos(pos))
        fmt::printf(format, args...)
        fmt::printf("\n")
        if debug.panic == 0 and strings::has_prefix(buildcfg::version, "go") and not strings::contains(buildcfg::version, "devel") {
            fmt::printf("\n")
            fmt::printf("Please file a bug report including a short program that triggers the error.\n")
            fmt::printf("https://go.dev/issue/new\n")
        } else {
            fmt::println()
            os::stdout.write(debug_pkg::stack())
            fmt::println()
        }
    }
    hcrash()
    error_exit()
}

// assert reports "assertion failed" with Fatalf, unless b is true.
export function assert(b: boolean) {
    if not b {
        fatalf("assertion failed")
    }
}

// assertf reports a fatal error with Fatalf, unless b is true.
export function assertf(b: boolean, format: string, args: [any]...) {
    if not b {
        fatalf(format, args...)
    }
}

// assertf_at reports a fatal error with FatalfAt, unless b is true.
export function assertf_at(b: boolean, pos: src::XPos, format: string, args: [any]...) {
    if not b {
        fatalf_at(pos, format, args...)
    }
}

// hcrash crashes the compiler when -h is set, to find out where a message is generated.
function hcrash() {
    if flag.lower_h != 0 {
        flush_errors()
        if flag.lower_o != "" {
            os::remove(flag.lower_o)
        }
        panic("-h")
    }
}

// error_exit handles an error-status exit.
// It flushes any pending errors, removes the output file, and exits.
export function error_exit() {
    flush_errors()
    if flag.lower_o != "" {
        os::remove(flag.lower_o)
    }
    os::exit(2)
}

// exit_if_errors calls ErrorExit if any errors have been reported.
export function exit_if_errors() {
    if errors() > 0 {
        error_exit()
    }
}

export let mutable autogenerated_pos: src::XPos
