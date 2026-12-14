// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file implements error reporting.

// Translated from go1.27.5 src/cmd/compile/internal/types2/errors.go
module types2

import cmd.compile.internal.syntax
import fmt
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
    pos: syntax::Pos,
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
function (mutable err: &Error_).addf(at: Poser, format: string, args: [any]...) {
    err.desc = err.desc.appending(ErrorDesc { pos: at_pos(at), msg: err.check.sprintf(format, args...) })
}

// Error_.add_alt_decl is a specialized form of addf reporting another declaration of obj.
function (mutable err: &Error_).add_alt_decl(obj: Object) {
    {
        let pos = obj.pos()
        if pos.is_known() {
            err.addf(obj, "other declaration of %s", obj.name())
        }
    }
}

function (err: &Error_).empty() -> boolean {
    return err.desc == nil
}

function (mutable err: &Error_).pos() -> syntax::Pos {
    if err.empty() {
        return nopos
    }
    return err.desc[0].pos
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
            if p.pos.is_known() {
                fmt::fprintf(&buf, "%s: ", p.pos)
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
        check.trace(err.pos(), "ERROR: %s (code = %d)", err.desc[0].msg, err.code)
    }
    let mutable multi_error = false
    if not IS_TYPES2 {
        {
            let mutable i = 1
            while i < err.desc.length() {
                if err.desc[i].pos.is_known() {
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
            check.handle_error(i, p.pos, err.code, p.msg, err.soft)
        }
    } else {
        check.handle_error(0, err.pos(), err.code, err.msg(), err.soft)
    }
    err.desc = nil
}

// Checker.handle_error should only be called by error_.report.
function (mutable check: &Checker).handle_error(index: integer, mutable pos: syntax::Pos, code: Code, mutable msg: string, soft: boolean) {
    assert(code != 0)
    if index == 0 {
        if check.environment.errpos.pos().is_known() {
            assert(check.environment.iota != nil)
            pos = check.environment.errpos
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
    let e = ErrorValue { pos: pos, msg: strip_annotations(msg), full: msg, soft: soft, code: code }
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

// The poser interface is used to extract the position of type-checker errors.
interface Poser {
    function pos() -> syntax::Pos
}

function (mutable check: &Checker).error(at: Poser, code: Code, msg: string) {
    let mutable err = check.new_error(code)
    err.addf(at, "%s", msg)
    err.report()
}

function (mutable check: &Checker).errorf(at: Poser, code: Code, format: string, args: [any]...) {
    let mutable err = check.new_error(code)
    err.addf(at, format, args...)
    err.report()
}

function (mutable check: &Checker).soft_errorf(at: Poser, code: Code, format: string, args: [any]...) {
    let mutable err = check.new_error(code)
    err.addf(at, format, args...)
    err.soft = true
    err.report()
}

function (mutable check: &Checker).version_errorf(at: Poser, v: GoVersion, format: string, args: [any]...) {
    let msg = check.sprintf(format, args...)
    let mutable err = check.new_error(UNSUPPORTED_FEATURE)
    err.addf(at, "%s requires %s or later", msg, v)
    err.report()
}

// at_pos reports the left (= start) position of at.
function at_pos(at: Poser) -> syntax::Pos {
    when at is {
        &Operand as x => {
            if x.expr != nil {
                return syntax::start_pos(x.expr)
            }
        }
        syntax::Node as x => {
            return syntax::start_pos(x)
        }
    }
    return at.pos()
}
