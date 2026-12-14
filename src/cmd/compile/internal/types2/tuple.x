// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/types2/tuple.go
module types2

// A Tuple represents an ordered list of variables; a nil *Tuple is a valid (empty) tuple.
// Tuples are used as components of signatures and to represent the type of multiple
// assignments; they are not first class types of Go.
export struct Tuple {
    vars: [&Var],
}

// new_tuple returns a new tuple for the given variables.
export function new_tuple(x: [&Var]...) -> &Tuple {
    if x.length() > 0 {
        return &Tuple { vars: x }
    }
    return nil
}

// Tuple.len returns the number variables of tuple t.
export function (t: &Tuple).len() -> integer {
    if t != nil {
        return t.vars.length()
    }
    return 0
}

// Tuple.at returns the i'th variable of tuple t.
export function (t: &Tuple).at(i: integer) -> &Var {
    return t.vars[i]
}

export function (t: &Tuple).underlying() -> Type {
    return t
}

export function (t: &Tuple).string() -> string {
    return type_string(t, nil)
}
