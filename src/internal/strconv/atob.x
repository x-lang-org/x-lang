// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/strconv/atob.go
module strconv

// parse_bool returns the boolean value represented by the string.
// It accepts 1, t, T, TRUE, true, True, 0, f, F, FALSE, false, False.
// Any other value returns an error.
export function parse_bool(str: string) -> (boolean, Error) {
    when str is {
        "1" | "t" | "T" | "true" | "TRUE" | "True" => {
            return (true, nil)
        }
        "0" | "f" | "F" | "false" | "FALSE" | "False" => {
            return (false, nil)
        }
    }
    return (false, ERR_SYNTAX)
}

// format_bool returns "true" or "false" according to the value of b.
export function format_bool(b: boolean) -> string {
    if b {
        return "true"
    }
    return "false"
}

// append_bool appends "true" or "false", according to the value of b,
// to dst and returns the extended buffer.
export function append_bool(dst: [byte], b: boolean) -> [byte] {
    if b {
        return dst.extend("true")
    }
    return dst.extend("false")
}
