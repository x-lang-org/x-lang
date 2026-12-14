// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/encoding/gob/error.go
module gob

import fmt

// A gobError is used to distinguish errors (panics) generated in this package.
struct GobError {
    err: Error,
}

// errorf is like error_ but takes Printf-style arguments to construct an error.
// It always prefixes the message with "gob: ".
function errorf(format: string, args: [any]...) {
    error_(fmt::errorf("gob: " + format, args...))
}

// error_ wraps the argument error and uses it as the argument to panic.
function error_(err: Error) {
    panic(GobError { err: err })
}

// catch_error is meant to be used as a deferred function to turn a panic(gobError) into a
// plain error. It overwrites the error return of the function that deferred its call.
function catch_error(mutable err: &Error) {
    {
        let e = recover()
        if e != nil {
            let (ge, ok) = try_as<GobError>(e)
            if not ok {
                panic(e)
            }
            *err = ge.err
        }
    }
}
