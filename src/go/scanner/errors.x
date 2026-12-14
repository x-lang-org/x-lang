// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/go/scanner/errors.go
module scanner

import fmt
import go.token
import io
import sort

// In an `ErrorList`, an error is represented by an *Error.
// The position Pos, if valid, points to the beginning of
// the offending token, and the error condition is described
// by Msg.
export struct ErrorValue {
    export pos: token::Position,
    export msg: string,
}

// ErrorValue.error implements the error interface.
export function (mutable e: ErrorValue).error() -> string {
    if e.pos.filename != "" or e.pos.is_valid() {
        return e.pos.string() + ": " + e.msg
    }
    return e.msg
}

// ErrorList is a list of *Errors.
// The zero value for an ErrorList is an empty ErrorList ready to use.
export type ErrorList = [&ErrorValue]

// ErrorList.add adds an `ErrorValue` with given position and error message to an `ErrorList`.
export function (mutable p: &ErrorList).add(pos: token::Position, msg: string) {
    *p = (*p).appending(&ErrorValue { pos: pos, msg: msg })
}

// ErrorList.reset resets an `ErrorList` to no errors.
export function (mutable p: &ErrorList).reset() {
    *p = (*p)[0..<0]
}

// `ErrorList` implements the sort Interface.
export function (p: ErrorList).len() -> integer {
    return p.length()
}

export function (mutable p: ErrorList).swap(i: integer, j: integer) {
    (p[i], p[j]) = (p[j], p[i])
}

export function (mutable p: ErrorList).less(i: integer, j: integer) -> boolean {
    let e = &p[i].pos
    let f = &p[j].pos
    if e.filename != f.filename {
        return e.filename < f.filename
    }
    if e.line != f.line {
        return e.line < f.line
    }
    if e.column != f.column {
        return e.column < f.column
    }
    return p[i].msg < p[j].msg
}

// ErrorList.sort sorts an `ErrorList`. *`ErrorValue` entries are sorted by position,
// other errors are sorted by error message, and before any *`ErrorValue`
// entry.
export function (p: ErrorList).sort() {
    sort::sort(p)
}

// ErrorList.remove_multiples sorts an `ErrorList` and removes all but the first error per line.
export function (mutable p: &ErrorList).remove_multiples() {
    sort::sort(p)
    let mutable last = token::Position {}
    let mutable i = 0
    for e in *p {
        if e.pos.filename != last.filename or e.pos.line != last.line {
            last = e.pos
            (*p)[i] = e
            i += 1
        }
    }
    *p = (*p)[0..<i]
}

// An `ErrorList` implements the error interface.
export function (p: ErrorList).error() -> string {
    when p.length() is {
        0 => {
            return "no errors"
        }
        1 => {
            return p[0].error()
        }
    }
    return fmt::sprintf("%s (and %d more errors)", p[0], p.length() - 1)
}

// ErrorList.err returns an error equivalent to this error list.
// If the list is empty, Err returns nil.
export function (p: ErrorList).err() -> Error {
    if p.length() == 0 {
        return nil
    }
    return p
}

// print_error is a utility function that prints a list of errors to w,
// one error per line, if the err parameter is an `ErrorList`. Otherwise
// it prints the err string.
export function print_error(w: io::Writer, err: Error) {
    {
        let (list, ok) = try_as<ErrorList>(err)
        if ok {
            for e in list {
                fmt::fprintf(w, "%s\n", e)
            }
        } else if err != nil {
            fmt::fprintf(w, "%s\n", err)
        }
    }
}
