// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file implements error reporting.

// Translated from go1.27.5 src/go/types/errors.go
module types

import fmt
import go.ast
import go.token
import internal.types.errors as .
import runtime
import strings

function assert(p: boolean) {
    if not p {
        let mutable msg = "assertion failed"
        {
            let (_, file, line, ok) = runtime::caller(1)
            if ok {
                msg = fmt::sprintf("%s:%d: %s", file, line, msg)
            }
        }
        panic(msg)
    }
}

// An errorDesc describes part of a type-checking error.
struct ErrorDesc {
    posn: Positioner,
    msg: string,
}

// An error_ represents a type-checking error.
// A new error_ is created with Checker.newError.
// To report an error_, call error_.report.
struct Error_ {
    check: &Checker,
    desc: [ErrorDesc],
    code: Code,
    soft: boolean,
}

// Checker.new_error returns a new error_ with the given error code.
function (check: &Checker).new_error(code: Code) -> &Error_ {
    if code == 0 {
        panic("error code must not be 0")
    }
    return &Error_ { check: check, code: code }
}

// Error_.addf adds formatted error information to err.
// It may be called multiple times to provide additional information.
// The position of the first call to addf determines the position of the reported Error.
// Subsequent calls to addf provide additional information in the form of additional lines
// in the error message (types2) or continuation errors identified by a tab-indented error
// message (go/types).
function (mutable err: &Error_).addf(at: Positioner, format: string, args: [any]...) {
    err.desc = err.desc.appending(ErrorDesc { posn: at, msg: err.check.sprintf(format, args...) })
}

// Error_.add_alt_decl is a specialized form of addf reporting another declaration of obj.
function (mutable err: &Error_).add_alt_decl(obj: Object) {
    {
        let pos = obj.pos()
        if pos.is_valid() {
            err.addf(obj, "other declaration of %s", obj.name())
        }
    }
}

function (err: &Error_).empty() -> boolean {
    return err.desc == nil
}

function (mutable err: &Error_).posn() -> Positioner {
    if err.empty() {
        return noposn
    }
    return err.desc[0].posn
}

// Error_.msg returns the formatted error message without the primary error position pos().
function (mutable err: &Error_).msg() -> string {
    if err.empty() {
        return "no error"
    }
    let mutable buf = strings::Builder {}
    for i in 0..<err.desc.length() {
        let p = &err.desc[i]
        if i > 0 {
            fmt::fprint(&buf, "\n\t")
            if p.posn.pos().is_valid() {
                fmt::fprintf(&buf, "%s: ", err.check.fset.position(p.posn.pos()))
            }
        }
        buf.write_string(p.msg)
    }
    return buf.string()
}

// Error_.report reports the error err, setting check.firstError if necessary.
function (mutable err: &Error_).report() {
    if err.empty() {
        panic("no error")
    }
    let mutable check = err.check
    if check.first_err != nil {
        let msg = err.desc[0].msg
        if strings::index(msg, "invalid operand") > 0 or strings::index(msg, "invalid type") > 0 {
            return
        }
    }
    if check.conf.trace {
        check.trace(err.posn().pos(), "ERROR: %s (code = %d)", err.desc[0].msg, err.code)
    }
    let mutable multi_error = false
    if not IS_TYPES2 {
        {
            let mutable i = 1
            while i < err.desc.length() {
                if err.desc[i].posn.pos().is_valid() {
                    multi_error = true
                    break
                }
                i += 1
            }
        }
    }
    if multi_error {
        for i in 0..<err.desc.length() {
            let p = &err.desc[i]
            check.handle_error(i, p.posn, err.code, p.msg, err.soft)
        }
    } else {
        check.handle_error(0, err.posn(), err.code, err.msg(), err.soft)
    }
    err.desc = nil
}

// Checker.handle_error should only be called by error_.report.
function (mutable check: &Checker).handle_error(index: integer, mutable posn: Positioner, code: Code, mutable msg: string, soft: boolean) {
    assert(code != 0)
    if index == 0 {
        if check.environment.errpos != nil and check.environment.errpos.pos().is_valid() {
            assert(check.environment.iota != nil)
            posn = check.environment.errpos
        }
        if code == INVALID_SYNTAX_TREE {
            msg = "invalid syntax tree: " + msg
        }
        if check.conf.error_url != "" {
            let url = fmt::sprintf(check.conf.error_url, code)
            {
                let i = strings::index(msg, "\n")
                if i >= 0 {
                    msg = msg[..<i] + url + msg[i..]
                } else {
                    msg += url
                }
            }
        }
    } else {
        msg = "\t" + msg
    }
    let span = span_of(posn)
    let mutable e = ErrorValue {
        fset: check.fset,
        pos: span.pos_field,
        msg: strip_annotations(msg),
        soft: soft,
        go116code: code,
        go116start: span.start,
        go116end: span.end,
    }
    if check.environment.errpos != nil {
        let span = span_of(check.environment.errpos)
        e.pos = span.pos_field
        e.go116start = span.start
        e.go116end = span.end
    }
    if check.first_err == nil {
        check.first_err = e
    }
    let f = check.conf.error
    if f == nil {
        panic(Bailout {})
    }
    f(e)
}

const INVALID_ARG = "invalid argument: "

const INVALID_OP = "invalid operation: "

// The positioner interface is used to extract the position of type-checker errors.
interface Positioner {
    function pos() -> token::Pos
}

function (mutable check: &Checker).error(at: Positioner, code: Code, msg: string) {
    let mutable err = check.new_error(code)
    err.addf(at, "%s", msg)
    err.report()
}

function (mutable check: &Checker).errorf(at: Positioner, code: Code, format: string, args: [any]...) {
    let mutable err = check.new_error(code)
    err.addf(at, format, args...)
    err.report()
}

function (mutable check: &Checker).soft_errorf(at: Positioner, code: Code, format: string, args: [any]...) {
    let mutable err = check.new_error(code)
    err.addf(at, format, args...)
    err.soft = true
    err.report()
}

function (mutable check: &Checker).version_errorf(at: Positioner, v: GoVersion, format: string, args: [any]...) {
    let msg = check.sprintf(format, args...)
    let mutable err = check.new_error(UNSUPPORTED_FEATURE)
    err.addf(at, "%s requires %s or later", msg, v)
    err.report()
}

// AtPos wraps a token.Pos to implement the positioner interface.
type AtPos = token::Pos

export function (s: AtPos).pos() -> token::Pos {
    return s as token::Pos
}

// PosSpan holds a position range along with a highlighted position within that
// range. This is used for positioning errors, with pos by convention being the
// first position in the source where the error is known to exist, and start
// and end defining the full span of syntax being considered when the error was
// detected. Invariant: start <= pos < end || start == pos == end.
struct PosSpan {
    start: token::Pos,
    pos_field: token::Pos,
    end: token::Pos,
}

export function (e: PosSpan).pos() -> token::Pos {
    return e.pos_field
}

// in_node creates a posSpan for the given node.
// Invariant: node.Pos() <= pos < node.End() (node.End() is the position of the
// first byte after node within the source).
function in_node(node: ast::Node, pos: token::Pos) -> PosSpan {
    let start = node.pos()
    let end = node.end()
    if DEBUG {
        assert(start <= pos and pos < end)
    }
    return PosSpan { start: start, pos_field: pos, end: end }
}

// span_of extracts an error span from the given positioner. By default this is
// the trivial span starting and ending at pos, but this span is expanded when
// the argument naturally corresponds to a span of source code.
function span_of(at: Positioner) -> PosSpan {
    when at is {
        nil => {
            panic("nil positioner")
        }
        PosSpan as x => {
            return x
        }
        ast::Node as x => {
            let pos = x.pos()
            return PosSpan { start: pos, pos_field: pos, end: x.end() }
        }
        &Operand as x => {
            if x.expr != nil {
                let pos = x.pos()
                return PosSpan { start: pos, pos_field: pos, end: x.expr.end() }
            }
            return PosSpan { start: nopos, pos_field: nopos, end: nopos }
        }
        _ => {
            let pos = at.pos()
            return PosSpan { start: pos, pos_field: pos, end: pos }
        }
    }
}
