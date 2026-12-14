// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/fmt/errors.go
module fmt

import errors
import internal.stringslite
import slices

// errorf formats according to a format specifier and returns the string as a
// value that satisfies error.
// If the format specifier includes a %w verb with an error operand,
// the returned error will implement an Unwrap method returning the operand.
// If there is more than one %w verb, the returned error will implement an
// Unwrap method returning a []error containing all the %w operands in the
// order they appear in the arguments.
// It is invalid to supply the %w verb with an operand that does not implement
// the error interface. The %w verb is otherwise a synonym for %v.
export function errorf(format: string, a: [any]...) -> Error {
    let mutable err: Error = nil
    {
        err = errorf_inner(format, a...)
        if err != nil {
            return err
        }
    }
    return errors::new(format)
}

// errorf_inner formats and returns an error value, or nil if no formatting is required.
function errorf_inner(format: string, a: [any]...) -> Error {
    if a.length() == 0 and stringslite::index_byte(format, '%') == -1 {
        return nil
    }
    let mutable p = new_printer()
    p.wrap_errs = true
    p.do_printf(format, a)
    let s = p.buf as string
    let mutable err: Error = nil
    when p.wrapped_errs.length() is {
        0 => {
            err = errors::new(s)
        }
        1 => {
            let mutable w = &WrapError { msg: s }
            (w.err, _) = try_as<Error>(a[p.wrapped_errs[0]])
            err = w
        }
        _ => {
            if p.reordered {
                slices::sort(p.wrapped_errs)
            }
            let mutable errs: [Error] = nil
            for (i, arg_num) in p.wrapped_errs {
                if i > 0 and p.wrapped_errs[i - 1] == arg_num {
                    continue
                }
                {
                    let (e, ok) = try_as<Error>(a[arg_num])
                    if ok {
                        errs = errs.appending(e)
                    }
                }
            }
            err = &WrapErrors { msg: s, errs: errs }
        }
    }
    p.free()
    return err
}

struct WrapError {
    msg: string,
    err: Error,
}

export function (e: &WrapError).error() -> string {
    return e.msg
}

export function (e: &WrapError).unwrap() -> Error {
    return e.err
}

struct WrapErrors {
    msg: string,
    errs: [Error],
}

export function (e: &WrapErrors).error() -> string {
    return e.msg
}

export function (e: &WrapErrors).unwrap() -> [Error] {
    return e.errs
}
