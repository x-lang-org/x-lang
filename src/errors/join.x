// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/errors/join.go
module errors

import unsafe

// join returns an error that wraps the given errors.
// Any nil error values are discarded.
// Join returns nil if every value in errs is nil.
// The error formats as the concatenation of the strings obtained
// by calling the Error method of each element of errs, with a newline
// between each string.
// A non-nil error returned by Join implements the Unwrap() []error method.
// The errors may be inspected with `is` and `as`.
export function join(errs: [Error]...) -> Error {
    let mutable n = 0
    for err in errs {
        if err != nil {
            n += 1
        }
    }
    if n == 0 {
        return nil
    }
    let mutable e = &JoinError { errs: ([Error])::with_capacity(n) }
    for err in errs {
        if err != nil {
            e.errs = e.errs.appending(err)
        }
    }
    return e
}

struct JoinError {
    errs: [Error],
}

export function (e: &JoinError).error() -> string {
    if e.errs.length() == 1 {
        return e.errs[0].error()
    }
    let mutable b = e.errs[0].error() as [byte]
    for err in e.errs[1..] {
        b = b.appending('\n')
        b = b.extend(err.error())
    }
    return unsafe::string(&b[0], b.length())
}

export function (e: &JoinError).unwrap() -> [Error] {
    return e.errs
}
